import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:scamshield/features/auth/domain/account.dart';

/// Why a Google sign-in didn't give an account.
enum GoogleSignInFailure {
  canceled, // user closed the chooser: say nothing
  notConfigured, // no GOOGLE_WEB_CLIENT_ID at build time, or wrong setup in Google Cloud
  unavailable, // no Google account UI on this device (e.g. no Play Services)
  failed, // anything else
}

class GoogleSignInError implements Exception {
  const GoogleSignInError(this.failure, [this.detail]);

  final GoogleSignInFailure failure;
  final String? detail; // for logs only, never shown to the user

  @override
  String toString() => 'GoogleSignInError($failure${detail == null ? '' : ': $detail'})';
}

/// Thin wrapper around google_sign_in 7.x.
///
/// Setup: build with `--dart-define=GOOGLE_WEB_CLIENT_ID=<web OAuth client ID>`.
/// Android uses it as serverClientId (Google requires the *web* client ID
/// there) and needs an Android OAuth client for the package name + SHA-1 in
/// the same Google Cloud project. Web uses it as clientId. See
/// docs/google-sign-in.md.
///
/// Only name, email and the Google user ID are used. No scopes are asked
/// for. The ID token is sent once to our backend (POST /auth/google), which
/// checks it with Google; it is never stored.
class GoogleAuth {
  GoogleAuth._();

  static final GoogleAuth instance = GoogleAuth._();

  static const webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  /// Without a client ID the Google button is hidden.
  bool get configured => webClientId.isNotEmpty;

  /// Web can't open the chooser from our own button: Google's rendered
  /// button must be used, and the result arrives on [webSignIns].
  bool get usesRenderedButton => kIsWeb;

  final _webSignIns = StreamController<GoogleProfile>.broadcast();
  final _webErrors = StreamController<GoogleSignInError>.broadcast();
  Future<void>? _ready;

  /// Sign-ins from Google's rendered button (web only).
  Stream<GoogleProfile> get webSignIns => _webSignIns.stream;
  Stream<GoogleSignInError> get webErrors => _webErrors.stream;

  /// initialize() may be called only once per app run.
  Future<void> ensureReady() => _ready ??= _init();

  Future<void> _init() async {
    if (!configured) throw const GoogleSignInError(GoogleSignInFailure.notConfigured, 'GOOGLE_WEB_CLIENT_ID not set');
    final g = GoogleSignIn.instance;
    await g.initialize(clientId: kIsWeb ? webClientId : null, serverClientId: kIsWeb ? null : webClientId);
    if (kIsWeb) {
      g.authenticationEvents.listen((event) {
        if (event is GoogleSignInAuthenticationEventSignIn) _webSignIns.add(_profile(event.user));
      }, onError: (Object e) => _webErrors.add(_map(e)));
    }
  }

  /// Opens Google's account chooser (Android). Throws [GoogleSignInError].
  Future<GoogleProfile> signIn() async {
    try {
      await ensureReady();
      final g = GoogleSignIn.instance;
      if (!g.supportsAuthenticate()) {
        throw const GoogleSignInError(GoogleSignInFailure.unavailable, 'authenticate() not supported here');
      }
      return _profile(await g.authenticate());
    } on GoogleSignInError {
      rethrow;
    } catch (e) {
      throw _map(e);
    }
  }

  /// Forget the Google session on this device, so the chooser shows again
  /// next time. Errors are ignored: the app account is logged out anyway.
  Future<void> signOut() async {
    if (!configured) return;
    try {
      await ensureReady();
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
  }

  static GoogleProfile _profile(GoogleSignInAccount a) =>
      GoogleProfile(id: a.id, email: a.email, displayName: a.displayName, idToken: a.authentication.idToken);

  static GoogleSignInError _map(Object e) {
    if (e is GoogleSignInError) return e;
    if (e is GoogleSignInException) {
      return switch (e.code) {
        // Note: a wrong SHA-1 or package name can also come back as
        // "canceled" on Android (see google_sign_in_android README).
        GoogleSignInExceptionCode.canceled => GoogleSignInError(GoogleSignInFailure.canceled, e.description),
        GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError =>
          GoogleSignInError(GoogleSignInFailure.notConfigured, e.description),
        GoogleSignInExceptionCode.uiUnavailable => GoogleSignInError(GoogleSignInFailure.unavailable, e.description),
        _ => GoogleSignInError(GoogleSignInFailure.failed, '${e.code}: ${e.description}'),
      };
    }
    return GoogleSignInError(GoogleSignInFailure.failed, e.toString());
  }
}
