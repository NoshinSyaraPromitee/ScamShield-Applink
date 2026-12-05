import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sign up / log in / log out.
/// Accounts are kept on this phone only (SharedPreferences); passwords are
/// stored as a salted, repeated SHA-256 hash, never as plain text.
final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

class Account {
  const Account({required this.name, required this.phone});

  final String name;
  final String phone;
}

enum AuthIssue { nameMissing, badPhone, shortPassword, phoneTaken, noAccount, wrongPassword }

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

  @override
  AuthState build() {
    final phone = _prefs.getString(PrefKeys.authSession);
    final user = phone == null ? null : _users()[phone];
    if (phone == null || user is! Map) return const AuthState();
    return AuthState(user: Account(name: user['name'] as String, phone: phone));
  }

  Future<bool> signUp({required String name, required String phone, required String password}) async {
    final n = name.trim();
    final p = normalizePhone(phone);
    final issue = n.isEmpty
        ? AuthIssue.nameMissing
        : !isValidBdPhone(p)
            ? AuthIssue.badPhone
            : password.length < 6
                ? AuthIssue.shortPassword
                : null;
    if (issue != null) return _fail(issue);

    state = const AuthState(busy: true);
    final users = _users();
    if (users.containsKey(p)) return _fail(AuthIssue.phoneTaken);

    final salt = _salt();
    users[p] = {'name': n, 'salt': salt, 'hash': _hash(salt, password)};
    await _prefs.setString(PrefKeys.authUsers, jsonEncode(users));
    await _prefs.setString(PrefKeys.authSession, p);
    state = AuthState(user: Account(name: n, phone: p));
    return true;
  }

  Future<bool> logIn({required String phone, required String password}) async {
    final p = normalizePhone(phone);
    if (!isValidBdPhone(p)) return _fail(AuthIssue.badPhone);

    state = const AuthState(busy: true);
    final user = _users()[p];
    if (user is! Map) return _fail(AuthIssue.noAccount);
    if (_hash(user['salt'] as String, password) != user['hash']) return _fail(AuthIssue.wrongPassword);

    await _prefs.setString(PrefKeys.authSession, p);
    state = AuthState(user: Account(name: user['name'] as String, phone: p));
    return true;
  }

  Future<void> logOut() async {
    await _prefs.remove(PrefKeys.authSession);
    state = const AuthState();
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