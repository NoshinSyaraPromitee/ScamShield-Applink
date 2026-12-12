import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/features/auth/domain/account.dart';

void main() {
  const profile = GoogleProfile(id: '1098765', email: 'rahima.test@gmail.com', displayName: 'Rahima Test');

  test('Google and phone accounts can never share a key', () {
    expect(googleAccountKey('1098765'), 'google:1098765');
    expect(isGoogleKey(googleAccountKey('01712345678')), true);
    expect(isGoogleKey('01712345678'), false);
  });

  test('a new Google account stores name, email and birth date only', () {
    final rec = googleAccountRecord(profile, DateTime(1960, 3, 9));
    expect(rec, {'provider': 'google', 'name': 'Rahima Test', 'email': 'rahima.test@gmail.com', 'dob': '1960-03-09'});
    expect(rec.containsKey('hash'), false);
    expect(rec.containsKey('salt'), false);
  });

  test('saved Google record becomes a Google account', () {
    final a = accountFromRecord(googleAccountKey(profile.id), googleAccountRecord(profile, DateTime(1960, 3, 9)))!;
    expect(a.isGoogle, true);
    expect(a.name, 'Rahima Test');
    expect(a.email, 'rahima.test@gmail.com');
    expect(a.phone, null);
    expect(a.contact, 'rahima.test@gmail.com');
    expect(a.birthDate, DateTime(1960, 3, 9));
  });

  test('old phone records still load unchanged', () {
    final a = accountFromRecord('01712345678', {'name': 'Karim', 'salt': 's', 'hash': 'h', 'dob': '1990-01-02'})!;
    expect(a.isGoogle, false);
    expect(a.phone, '01712345678');
    expect(a.contact, '01712345678');
    expect(a.birthDate, DateTime(1990, 1, 2));
    // accounts made before the birth-date field still work
    expect(accountFromRecord('01712345678', {'name': 'Karim', 'salt': 's', 'hash': 'h'})!.birthDate, null);
  });

  test('broken records are ignored, not crashed on', () {
    expect(accountFromRecord('01712345678', null), null);
    expect(accountFromRecord('01712345678', 'junk'), null);
    expect(accountFromRecord('google:1', {'email': 'x@y.z'}), null);
  });

  test('no display name: use the part of the email before @', () {
    expect(const GoogleProfile(id: '1', email: 'karim.bd@gmail.com').name, 'karim.bd');
    expect(const GoogleProfile(id: '1', email: 'karim.bd@gmail.com', displayName: '  ').name, 'karim.bd');
  });

  test('signing in again refreshes name/email but keeps the birth date', () {
    final saved = googleAccountRecord(profile, DateTime(1960, 3, 9));
    final fresh = refreshGoogleRecord(
      saved,
      const GoogleProfile(id: '1098765', email: 'rahima.new@gmail.com', displayName: 'Rahima Begum'),
    );
    expect(fresh['name'], 'Rahima Begum');
    expect(fresh['email'], 'rahima.new@gmail.com');
    expect(fresh['dob'], '1960-03-09');
  });

  test('age check', () {
    expect(ageOn(DateTime(1960, 12, 13), DateTime(2026, 12, 12)), 65);
    expect(ageOn(DateTime(1960, 12, 12), DateTime(2026, 12, 12)), 66);
    expect(isPlausibleAge(4), false);
    expect(isPlausibleAge(5), true);
    expect(isPlausibleAge(120), true);
    expect(isPlausibleAge(121), false);
  });

  test('the Google ID token is never saved on the phone', () {
    const withToken = GoogleProfile(id: '1098765', email: 'rahima.test@gmail.com', displayName: 'Rahima Test', idToken: 'eyJ.secret.sig');
    final rec = googleAccountRecord(withToken, DateTime(1960, 3, 9));
    expect(rec.values.any((v) => v.toString().contains('eyJ')), false);
    expect(refreshGoogleRecord(rec, withToken).values.any((v) => v.toString().contains('eyJ')), false);
  });

  test('birth date from the backend', () {
    expect(parseIsoDate('1960-03-09'), DateTime(1960, 3, 9));
    expect(parseIsoDate(null), null);
    expect(parseIsoDate('09/03/1960'), null);
    expect(parseIsoDate(19600309), null);
  });
}
