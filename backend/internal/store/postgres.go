// Package store saves ScamShield state in Postgres (Supabase).
// It holds only who is subscribed and who is paired; never message text.
package store

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/scamshield/backend/internal/server"
)

// codeTTL matches the Family Guard code lifetime (15 minutes).
const codeTTL = 15 * time.Minute

// PG implements server.Persist on a Postgres connection pool.
type PG struct {
	pool *pgxpool.Pool
}

var _ server.Persist = (*PG)(nil)

// Open connects to url (DATABASE_URL, Supabase "Session pooler" string)
// and checks the connection.
func Open(ctx context.Context, url string) (*PG, error) {
	cfg, err := pgxpool.ParseConfig(url)
	if err != nil {
		return nil, fmt.Errorf("parse DATABASE_URL: bad format, expected postgresql://user:password@host:5432/postgres") // never echo it: it has the password
	}
	cfg.MaxConns = 4 // free Supabase tier: keep the pool small
	pool, err := pgxpool.NewWithConfig(ctx, cfg)
	if err != nil {
		return nil, err
	}
	if err := pool.Ping(ctx); err != nil {
		pool.Close()
		return nil, err
	}
	return &PG{pool: pool}, nil
}

func (p *PG) Close() { p.pool.Close() }

func (p *PG) LoadSubscribers(ctx context.Context) ([]string, error) {
	rows, err := p.pool.Query(ctx, `select user_id from subscribers where status = 'REGISTERED'`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var u string
		if err := rows.Scan(&u); err != nil {
			return nil, err
		}
		out = append(out, u)
	}
	return out, rows.Err()
}

func (p *PG) SetSubscriber(ctx context.Context, user string, active bool) error {
	status := "UNREGISTERED"
	if active {
		status = "REGISTERED"
	}
	_, err := p.pool.Exec(ctx, `
        insert into subscribers (user_id, status, updated_at) values ($1, $2, now())
        on conflict (user_id) do update set status = excluded.status, updated_at = now()`,
		user, status)
	return err
}

func (p *PG) LoadPairs(ctx context.Context) (map[string][]string, error) {
	rows, err := p.pool.Query(ctx, `select parent, child from guardians order by created_at`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string][]string{}
	for rows.Next() {
		var parent, child string
		if err := rows.Scan(&parent, &child); err != nil {
			return nil, err
		}
		out[parent] = append(out[parent], child)
	}
	return out, rows.Err()
}

func (p *PG) AddPair(ctx context.Context, parent, child string) error {
	_, err := p.pool.Exec(ctx,
		`insert into guardians (parent, child) values ($1, $2) on conflict do nothing`, parent, child)
	return err
}

func (p *PG) RemoveUser(ctx context.Context, user string) error {
	_, err := p.pool.Exec(ctx, `delete from guardians where parent = $1 or child = $1`, user)
	return err
}

func (p *PG) LoadCodes(ctx context.Context) (map[string]server.CodeRecord, error) {
	// Clean up expired codes first, then load the rest.
	if _, err := p.pool.Exec(ctx, `delete from guard_codes where created_at < $1`, time.Now().Add(-codeTTL)); err != nil {
		return nil, err
	}
	rows, err := p.pool.Query(ctx, `select code, parent, created_at from guard_codes`)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	out := map[string]server.CodeRecord{}
	for rows.Next() {
		var code, parent string
		var at time.Time
		if err := rows.Scan(&code, &parent, &at); err != nil {
			return nil, err
		}
		out[code] = server.CodeRecord{Parent: parent, At: at}
	}
	return out, rows.Err()
}

func (p *PG) SaveCode(ctx context.Context, code, parent string, at time.Time) error {
	_, err := p.pool.Exec(ctx, `
        insert into guard_codes (code, parent, created_at) values ($1, $2, $3)
        on conflict (code) do update set parent = excluded.parent, created_at = excluded.created_at`,
		code, parent, at)
	return err
}

func (p *PG) DeleteCode(ctx context.Context, code string) error {
	_, err := p.pool.Exec(ctx, `delete from guard_codes where code = $1`, code)
	return err
}

var _ server.ReportStore = (*PG)(nil)

// LoadReports returns scam-number reports newer than since (hashes only).
// Table: see backend/sql/number_reports.sql.
func (p *PG) LoadReports(ctx context.Context, since time.Time) ([]server.ReportRecord, error) {
	rows, err := p.pool.Query(ctx, `select number_hash, reporter_hash, created_at from number_reports where created_at >= $1`, since)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []server.ReportRecord
	for rows.Next() {
		var r server.ReportRecord
		if err := rows.Scan(&r.Number, &r.Reporter, &r.At); err != nil {
			return nil, err
		}
		out = append(out, r)
	}
	return out, rows.Err()
}

func (p *PG) SaveReport(ctx context.Context, r server.ReportRecord) error {
	_, err := p.pool.Exec(ctx, `
        insert into number_reports (number_hash, reporter_hash, created_at) values ($1, $2, $3)
        on conflict (number_hash, reporter_hash) do update set created_at = excluded.created_at`,
		r.Number, r.Reporter, r.At)
	return err
}

// Google app accounts (sql/app_users.sql): a hash of the Google user ID and
// the birth date only. No email, no name, no token.

var _ server.AccountStore = (*PG)(nil)

func (p *PG) GetAccount(ctx context.Context, userHash string) (server.AccountRecord, bool, error) {
	r := server.AccountRecord{UserHash: userHash}
	err := p.pool.QueryRow(ctx,
		`select birth_date, created_at, last_seen from app_users where user_hash = $1`, userHash).
		Scan(&r.BirthDate, &r.CreatedAt, &r.LastSeen)
	if errors.Is(err, pgx.ErrNoRows) {
		return r, false, nil
	}
	return r, err == nil, err
}

func (p *PG) SaveAccount(ctx context.Context, r server.AccountRecord) error {
	_, err := p.pool.Exec(ctx, `
        insert into app_users (user_hash, birth_date, created_at, last_seen) values ($1, $2, $3, $4)
        on conflict (user_hash) do update set birth_date = excluded.birth_date, last_seen = excluded.last_seen`,
		r.UserHash, r.BirthDate, r.CreatedAt, r.LastSeen)
	return err
}

func (p *PG) DeleteAccount(ctx context.Context, userHash string) error {
	_, err := p.pool.Exec(ctx, `delete from app_users where user_hash = $1`, userHash)
	return err
}
