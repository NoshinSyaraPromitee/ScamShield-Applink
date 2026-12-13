import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/profile/profile_controller.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:scamshield/features/auth/data/google_accounts_api.dart';
import 'package:scamshield/features/auth/data/google_auth.dart';
import 'package:scamshield/features/auth/domain/account.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:scamshield/features/auth/domain/account.dart';

/// Sign up / log in / log out, with a phone number + password or with Google.
/// Phone accounts are kept on this phone only (SharedPreferences); passwords
/// are stored as a salted, repeated SHA-256 hash, never as plain text.
/// Google accounts are also saved on our backend (POST /auth/google: a hash
/// of the Google ID + birth date), so they work on a new phone; this phone
/// keeps name, email and birth date (see domain/account.dart).
final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

enum AuthIssue {
  nameMissing,
  badPhone,
  badBirthDate,
  shortPassword,
  phoneTaken,
  noAccount,
  wrongPassword,
  googleNotSetUp,
  googleUnavailable,
  googleFailed,
}

/// What happened after the Google chooser closed.
enum GoogleOutcome { signedIn, needsBirthDate, canceled, failed }

class AuthState {
  const AuthState({this.user, this.busy = false, this.issue});

  final Account? user;
  final bool busy;
  final AuthIssue? issue;

  bool get signedIn => user != null;
}

/// 01XXXXXXXXX; also accepts +880 / 880 and spaces or dashes.
String normalizePhone(String raw) {
  var d = raw.replaceAll(RegExp(r'[^0-9+]'), '');
  if (d.startsWith('+880')) {
    d = '0${d.substring(4)}';
  } else if (d.startsWith('880') && d.length == 13) {
    d = '0${d.substring(3)}';
  }
  return d;
}

bool isValidBdPhone(String phone) => RegExp(r'^01[3-9][0-9]{8}$').hasMatch(phone);

class AuthController extends Notifier<AuthState> {
  SharedPreferences get _prefs => getIt<SharedPreferences>();
  GoogleAccountsApi get _accounts => GoogleAccountsApi(getIt<Dio>());

  /// A Google user who still has to choose a birth date (first sign-in on
  /// this phone). Kept only in memory until the account is made.
  GoogleProfile? _pendingGoogle;

  /// The Google user waiting for the birth-date step, if any.
  GoogleProfile? get pendingGoogle => _pendingGoogle;

  @override
  AuthState build() {
    final key = _prefs.getString(PrefKeys.authSession);
    final user = key == null ? null : accountFromRecord(key, _users()[key]);
    return user == null ? const AuthState() : AuthState(user: user);
  }

  Future<bool> signUp({
    required String name,
    required String phone,
    required String password,
    required DateTime? birthDate,
  }) async {
    final n = name.trim();
    final p = normalizePhone(phone);
    final age = birthDate == null ? null : ageOn(birthDate, DateTime.now());
    final issue = n.isEmpty
        ? AuthIssue.nameMissing
        : !isValidBdPhone(p)
            ? AuthIssue.badPhone
            : (age == null || !isPlausibleAge(age))
                ? AuthIssue.badBirthDate
                : password.length < 6
                    ? AuthIssue.shortPassword
                    : null;
    if (issue != null) return _fail(issue);

    state = const AuthState(busy: true);
    final users = _users();
    if (users.containsKey(p)) return _fail(AuthIssue.phoneTaken);

    final salt = _salt();
    users[p] = {'name': n, 'salt': salt, 'hash': _hash(salt, password), 'dob': isoDate(birthDate!)};
    await _prefs.setString(PrefKeys.authUsers, jsonEncode(users));
    await _prefs.setString(PrefKeys.authSession, p);
    await _applyAge(birthDate, newAccount: true);
    state = AuthState(user: Account(name: n, phone: p, birthDate: birthDate));
    return true;
  }

  Future<bool> logIn({required String phone, required String password}) async {
    final p = normalizePhone(phone);
    if (!isValidBdPhone(p)) return _fail(AuthIssue.badPhone);

    state = const AuthState(busy: true);
    final user = _users()[p];
    if (user is! Map || user['salt'] is! String) return _fail(AuthIssue.noAccount);
    if (_hash(user['salt'] as String, password) != user['hash']) return _fail(AuthIssue.wrongPassword);

    await _prefs.setString(PrefKeys.authSession, p);
    final account = accountFromRecord(p, user)!;
    await _applyAge(account.birthDate, newAccount: false);
    state = AuthState(user: account);
    return true;
  }

  /// Android: opens Google's account chooser.
  Future<GoogleOutcome> signInWithGoogle() async {
    state = const AuthState(busy: true);
    try {
      return await useGoogleProfile(await GoogleAuth.instance.signIn());
    } on GoogleSignInError catch (e) {
      return googleFailed(e);
    }
  }

  /// A Google sign-in finished (from [signInWithGoogle], or from Google's
  /// button on web). The backend checks the token and says whether it knows
  /// this account (then it works on a new phone too). Without the backend,
  /// the account on this phone is used. Asks for the birth date only for a
  /// brand-new account.
  Future<GoogleOutcome> useGoogleProfile(GoogleProfile profile) async {
    state = const AuthState(busy: true);
    final key = googleAccountKey(profile.id);
    final users = _users();
    final saved = users[key];
    final local = saved is Map ? accountFromRecord(key, saved) : null;

    ServerGoogleAccount? server;
    final token = profile.idToken;
    if (token != null) {
      try {
        server = await _accounts.signIn(token);
        // Known here but not on the server yet (made while offline): send it.
        if (server != null && server.needsBirthDate && local?.birthDate != null) {
          server = await _accounts.signIn(token, birthDate: local!.birthDate);
        }
      } on GoogleSignInError catch (e) {
        return googleFailed(e);
      }
    }

    final birthDate = server?.birthDate ?? local?.birthDate;
    if (birthDate == null) {
      _pendingGoogle = profile;
      state = const AuthState();
      return GoogleOutcome.needsBirthDate;
    }
    users[key] = saved is Map
        ? (refreshGoogleRecord(saved, profile)..['dob'] = isoDate(birthDate)) // name/email may have changed
        : googleAccountRecord(profile, birthDate); // new phone: restored from the server
    await _prefs.setString(PrefKeys.authUsers, jsonEncode(users));
    await _prefs.setString(PrefKeys.authSession, key);
    final account = accountFromRecord(key, users[key])!;
    await _applyAge(account.birthDate, newAccount: saved is! Map); // new phone: set the look like a new account
    state = AuthState(user: account);
    return GoogleOutcome.signedIn;
  }

  /// Makes the Google account once the new user has chosen a birth date.
  Future<bool> finishGoogleSignUp(DateTime? birthDate) async {
    final profile = _pendingGoogle;
    if (profile == null) return _fail(AuthIssue.googleFailed);
    final age = birthDate == null ? null : ageOn(birthDate, DateTime.now());
    if (age == null || !isPlausibleAge(age)) return _fail(AuthIssue.badBirthDate);

    state = const AuthState(busy: true);
    final token = profile.idToken;
    if (token != null) {
      try {
        // Offline is fine (null): the next sign-in sends the birth date.
        await _accounts.signIn(token, birthDate: birthDate);
      } on GoogleSignInError catch (e) {
        googleFailed(e);
        return false;
      }
    }
    final key = googleAccountKey(profile.id);
    final users = _users()..[key] = googleAccountRecord(profile, birthDate!);
    await _prefs.setString(PrefKeys.authUsers, jsonEncode(users));
    await _prefs.setString(PrefKeys.authSession, key);
    await _applyAge(birthDate, newAccount: true);
    _pendingGoogle = null;
    state = AuthState(user: accountFromRecord(key, users[key]));
    return true;
  }

  /// The new Google user closed the birth-date step: nothing is saved.
  Future<void> cancelGoogleSignUp() async {
    _pendingGoogle = null;
    await GoogleAuth.instance.signOut();
    state = const AuthState();
  }

  GoogleOutcome googleFailed(GoogleSignInError e) {
    switch (e.failure) {
      case GoogleSignInFailure.canceled:
        state = const AuthState();
        return GoogleOutcome.canceled;
      case GoogleSignInFailure.notConfigured:
        _fail(AuthIssue.googleNotSetUp);
      case GoogleSignInFailure.unavailable:
        _fail(AuthIssue.googleUnavailable);
      case GoogleSignInFailure.failed:
        _fail(AuthIssue.googleFailed);
    }
    return GoogleOutcome.failed;
  }

  /// One-tap demo account for judges and testers (no typing). The older demo
  /// is 65, so the app opens in the 60+ look with big text.
  Future<void> tryDemo({required bool older}) async {
    final now = DateTime.now();
    final phone = older ? '01700000065' : '01700000025';
    final name = older ? 'Demo user (65)' : 'Demo user (25)';
    final birthDate = DateTime(now.year - (older ? 65 : 25), 1, 1);
    state = const AuthState(busy: true);
    final users = _users();
    users[phone] = {'name': name, 'salt': '', 'hash': '', 'dob': isoDate(birthDate)};
    await _prefs.setString(PrefKeys.authUsers, jsonEncode(users));
    await _prefs.setString(PrefKeys.authSession, phone);
    await _applyAge(birthDate, newAccount: true);
    state = AuthState(user: Account(name: name, phone: phone, birthDate: birthDate));
  }

  Future<void> logOut() async {    final wasGoogle = state.user?.isGoogle ?? false;
    await _prefs.remove(PrefKeys.authSession);
    state = const AuthState();
    if (wasGoogle) await GoogleAuth.instance.signOut();
  }

  /// The birth date replaces the separate age question: it sets the look
  /// (60+ classic, under 60 orange). Large text is only chosen for a new
  /// account, so a later log in never overrides the user's own setting.
  Future<void> _applyAge(DateTime? birthDate, {required bool newAccount}) async {
    if (birthDate == null) return; // older account: the age question asks once
    final age = ageOn(birthDate, DateTime.now());
    if (newAccount) await ref.read(settingsControllerProvider.notifier).setLargeText(age >= 60);
    await ref.read(profileProvider.notifier).setAge(age);
  }

  void clearIssue() {
    if (state.issue != null) state = AuthState(user: state.user);
  }

  bool _fail(AuthIssue issue) {
    state = AuthState(issue: issue);
    return false;
  }

  Map<String, dynamic> _users() {
    final raw = _prefs.getString(PrefKeys.authUsers);
    if (raw == null) return {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static String _salt() {
    final r = Random.secure();
    return base64Encode(List<int>.generate(16, (_) => r.nextInt(256)));
  }

  static String _hash(String salt, String password) {
    List<int> bytes = utf8.encode('$salt:$password');
    for (var i = 0; i < 5000; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Encode(bytes);
  }
}