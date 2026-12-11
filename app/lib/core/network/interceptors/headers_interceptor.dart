import 'dart:math';

import 'package:dio/dio.dart';
import 'package:scamshield/core/config/app_config.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HeadersInterceptor extends Interceptor {
  HeadersInterceptor(this._prefs, this._config);

  final SharedPreferences _prefs;
  final AppConfig _config;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['Accept-Language'] = _prefs.getString(PrefKeys.locale) ?? 'bn';
    options.headers['X-App-Flavor'] = _config.flavor.name;
    options.headers['X-Client'] = 'scamshield-flutter';
    options.headers['X-Device-Id'] = _deviceId();
    handler.next(options);
  }

  /// A random ID for this install (no phone number, no name). The backend
  /// uses it so one install counts once per reported number.
  String _deviceId() {
    final saved = _prefs.getString(PrefKeys.deviceId);
    if (saved != null) return saved;
    final r = Random.secure();
    final id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    _prefs.setString(PrefKeys.deviceId, id);
    return id;
  }
}