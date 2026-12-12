/// Accounts kept on this phone. Pure Dart (no Flutter), so it can be unit
/// tested on its own.
///
/// Two kinds share one store (SharedPreferences, key auth.users):
///   - phone accounts, keyed by the number (01XXXXXXXXX), with a salted
///     password hash;
///   - Google accounts, keyed by "google:<Google user ID>", with name and
///     email only. No password, and the Google token is never stored.
library;

enum AccountProvider { phone, google }

class Account {
  const Account({required this.name, this.phone, this.email, this.birthDate, this.provider = AccountProvider.phone});

  final String name;
  final String? phone; // phone accounts only
  final String? email; // Google accounts only
  final DateTime? birthDate;
  final AccountProvider provider;

  bool get isGoogle => provider == AccountProvider.google;

  /// The line shown under the name in Settings.
  String get contact => phone ?? email ?? '';
}

/// The Google user as returned by the sign-in, before it becomes an account.
class GoogleProfile {
  const GoogleProfile({required this.id, required this.email, this.displayName, this.idToken});

  final String id; // stable Google user ID
  final String email;
  final String? displayName;

  /// Google's signed ID token, sent once to our backend so it can check who
  /// this is. Kept in memory only, never saved.
  final String? idToken;

  /// Display name, or the part of the email before "@" if Google gives none.
  String get name {
    final n = displayName?.trim() ?? '';
    if (n.isNotEmpty) return n;
    final at = email.indexOf('@');
    return at > 0 ? email.substring(0, at) : email;
  }
}

const _googlePrefix = 'google:';

/// Store key for a Google account. Phone keys start with "01", so the two
/// kinds can never collide.
String googleAccountKey(String googleId) => '$_googlePrefix$googleId';

bool isGoogleKey(String key) => key.startsWith(_googlePrefix);

/// Parses "YYYY-MM-DD" from the backend; null if missing or malformed.
DateTime? parseIsoDate(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)) return null;
  return DateTime.tryParse(v);
}

/// The record saved for a new Google account.
Map<String, dynamic> googleAccountRecord(GoogleProfile p, DateTime birthDate) => {
  'provider': 'google',
  'name': p.name,
  'email': p.email,
  'dob': isoDate(birthDate),
};

/// Turns a saved record back into an Account; null if the record is broken.
Account? accountFromRecord(String key, Object? record) {
  if (record is! Map) return null;
  final name = record['name'];
  if (name is! String || name.isEmpty) return null;
  final dob = record['dob'] is String ? DateTime.tryParse(record['dob'] as String) : null;
  if (isGoogleKey(key) || record['provider'] == 'google') {
    final email = record['email'];
    return Account(name: name, email: email is String ? email : null, birthDate: dob, provider: AccountProvider.google);
  }
  return Account(name: name, phone: key, birthDate: dob);
}

/// A Google profile with fresh details from Google (name or email may have
/// changed since the account was made); keeps the saved birth date.
Map<String, dynamic> refreshGoogleRecord(Map<dynamic, dynamic> saved, GoogleProfile p) => {
  ...saved.map((k, v) => MapEntry(k.toString(), v)),
  'provider': 'google',
  'name': p.name,
  'email': p.email,
};

/// Full years on [today] for someone born on [birth].
int ageOn(DateTime birth, DateTime today) {
  var age = today.year - birth.year;
  if (today.month < birth.month || (today.month == birth.month && today.day < birth.day)) age--;
  return age;
}

/// Ages the app accepts at sign up.
bool isPlausibleAge(int age) => age >= 5 && age <= 120;

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
