import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/profile/profile_controller.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Sign up / log in / log out.
/// Accounts are kept on this phone only (SharedPreferences); passwords are
/// stored as a salted, repeated SHA-256 hash, never as plain text.
final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

class Account {
  const Account({required this.name, required this.phone, this.birthDate});

  final String name;
  final String phone;
  final DateTime? birthDate;
}

/// Full years on [today] for someone born on [birth].
int ageOn(DateTime birth, DateTime today) {
  var age = today.year - birth.year;
  if (today.month < birth.month || (today.month == birth.month && today.day < birth.day)) age--;
  return age;
}

String _isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime? _parseDate(Object? v) => v is String ? DateTime.tryParse(v) : null;

enum AuthIssue { nameMissing, badPhone, badBirthDate, shortPassword, phoneTaken, noAccount, wrongPassword }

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
    return AuthState(user: Account(name: user['name'] as String, phone: phone, birthDate: _parseDate(user['dob'])));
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
            : (age == null || age < 5 || age > 120)
                ? AuthIssue.badBirthDate
                : password.length < 6
                    ? AuthIssue.shortPassword
                    : null;
    if (issue != null) return _fail(issue);

    state = const AuthState(busy: true);
    final users = _users();
    if (users.containsKey(p)) return _fail(AuthIssue.phoneTaken);

    final salt = _salt();
    users[p] = {'name': n, 'salt': salt, 'hash': _hash(salt, password), 'dob': _isoDate(birthDate!)};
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
    if (user is! Map) return _fail(AuthIssue.noAccount);
    if (_hash(user['salt'] as String, password) != user['hash']) return _fail(AuthIssue.wrongPassword);

    await _prefs.setString(PrefKeys.authSession, p);
    final dob = _parseDate(user['dob']);
    await _applyAge(dob, newAccount: false);
    state = AuthState(user: Account(name: user['name'] as String, phone: p, birthDate: dob));
    return true;
  }

  Future<void> logOut() async {
    await _prefs.remove(PrefKeys.authSession);
    state = const AuthState();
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