import 'package:dio/dio.dart';
import 'package:scamshield/core/network/api_endpoints.dart';
import 'package:scamshield/features/auth/data/google_auth.dart';
import 'package:scamshield/features/auth/domain/account.dart';

/// What our backend knows about a Google user (POST /auth/google).
/// Name and email come from Google's verified token; the server itself only
/// stores a hash of the Google ID and the birth date.
class ServerGoogleAccount {
  const ServerGoogleAccount({required this.needsBirthDate, this.birthDate});

  final bool needsBirthDate;
  final DateTime? birthDate;
}

/// Talks to POST /auth/google. Returns null when the backend can't be used
/// (offline, mock mode, not set up): the app then keeps the account on this
/// phone only and tries again at the next sign-in.
class GoogleAccountsApi {
  GoogleAccountsApi(this._dio);

  final Dio _dio;

  /// Throws [GoogleSignInError] (notConfigured) if the backend says the token
  /// is not valid for this app: that is a setup problem (client IDs differ),
  /// and the user must not be signed in on an unchecked token.
  Future<ServerGoogleAccount?> signIn(String idToken, {DateTime? birthDate}) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.authGoogle,
        data: {'id_token': idToken, if (birthDate != null) 'birth_date': isoDate(birthDate)},
      );
      final d = r.data;
      if (d == null) return null;
      return ServerGoogleAccount(
        needsBirthDate: d['needs_birth_date'] == true,
        birthDate: parseIsoDate(d['birth_date']),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        throw const GoogleSignInError(GoogleSignInFailure.notConfigured, 'backend rejected the Google token (401)');
      }
      return null; // offline, 503 (not enabled), 429, ...
    } catch (_) {
      return null;
    }
  }
}
