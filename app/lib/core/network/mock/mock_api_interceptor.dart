import 'package:dio/dio.dart';
import 'package:scamshield/core/network/api_endpoints.dart';
import 'package:scamshield/core/network/mock/mock_data.dart';
import 'package:scamshield/core/network/mock/mock_scan_analyzer.dart';
import 'package:scamshield/features/simulator/data/datasources/bundled_lessons.dart';

/// Answers API calls locally until every backend endpoint is live.
/// Turn off completely with --dart-define=MOCK_API=false
///
/// LIVE_SCAN=true sends POST /scan/check to the real Go backend (API_URL)
/// and keeps everything else mocked. LIVE_GUARD=true does the same for the
/// Family Guard calls (/family/status, /family/pair); the parent gets the code
/// by SMS ("scam guard") and the app enters it here. If the backend can't be reached
/// (laptop off, no internet), the scan falls back to the offline copy of
/// the rules, so the app never breaks in front of a user or a judge.
class MockApiInterceptor extends Interceptor {
  bool _paired = false;

  static const _liveScan = bool.fromEnvironment('LIVE_SCAN');

  static const _liveGuard = bool.fromEnvironment('LIVE_GUARD');

  /// Number reports go live with LIVE_REPORTS, or together with LIVE_SCAN.
  static const _liveReports = bool.fromEnvironment('LIVE_REPORTS') || _liveScan;

  /// Google accounts on the backend go live with LIVE_ACCOUNTS, or with LIVE_SCAN.
  static const _liveAccounts = bool.fromEnvironment('LIVE_ACCOUNTS') || _liveScan;

  bool _isAccounts(RequestOptions o) => o.path == ApiEndpoints.authGoogle || o.path == ApiEndpoints.authGoogleDelete;

  bool _isGuard(RequestOptions o) => o.path == ApiEndpoints.familyStatus || o.path == ApiEndpoints.familyPair;

  bool _isScan(RequestOptions o) => o.method == 'POST' && o.path == ApiEndpoints.scanCheck;

  bool _isReports(RequestOptions o) => o.path == ApiEndpoints.report || o.path == ApiEndpoints.lookup;

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (_liveScan && _isScan(options)) {
      options.headers['ngrok-skip-browser-warning'] = 'true';
      options.connectTimeout = const Duration(seconds: 5);
      options.receiveTimeout = const Duration(seconds: 8);
      handler.next(options); // real backend
      return;
    }

    if (_liveReports && _isReports(options)) {
      options.headers['ngrok-skip-browser-warning'] = 'true';
      options.connectTimeout = const Duration(seconds: 5);
      options.receiveTimeout = const Duration(seconds: 8);
      handler.next(options); // real backend
      return;
    }

    if (_liveAccounts && _isAccounts(options)) {
      options.headers['ngrok-skip-browser-warning'] = 'true';
      options.connectTimeout = const Duration(seconds: 5);
      options.receiveTimeout = const Duration(seconds: 10);
      handler.next(options); // real backend
      return;
    }

    if (_liveGuard && _isGuard(options)) {
      options.connectTimeout = const Duration(seconds: 5);
      handler.next(options); // real backend
      return;
    }

    await Future<void>.delayed(const Duration(milliseconds: 1200)); // shows the shimmer
    final body = _body(options);

    switch ((options.method, options.path)) {
      case ('POST', ApiEndpoints.scanCheck):
        _ok(handler, options, _offlineScan(body));
      case ('GET', ApiEndpoints.lessons):
        _ok(handler, options, await loadBundledLessons()); // same 30 lessons as the backend
      case ('GET', ApiEndpoints.helplines):
        _ok(handler, options, MockData.helplines);
      case ('GET', ApiEndpoints.familyStatus):
        _ok(handler, options, _paired ? MockData.guardian() : <String, dynamic>{'paired': false});
      case ('POST', ApiEndpoints.familyPair):
        {
          if (body['code'] == '0000') {
            _fail(handler, options, 400); // try 0000 to see the error state
          } else {
            _paired = true;
            _ok(handler, options, MockData.guardian());
          }
        }
      case ('GET', ApiEndpoints.lookup):
        _ok(handler, options, <String, dynamic>{'reports': 0}); // offline: never guess a warning
      case ('POST', ApiEndpoints.report):
        _fail(handler, options, 503); // offline: the app suggests SMS instead
      case ('POST', ApiEndpoints.authGoogle):
      case ('POST', ApiEndpoints.authGoogleDelete):
        _fail(handler, options, 503); // offline: Google accounts stay on this phone
      default:
        _fail(handler, options, 404);
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final o = err.requestOptions;
    if (_liveScan && _isScan(o)) {
      // Backend unreachable or erroring: answer with the offline rules instead.
      handler.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: _offlineScan(_body(o))));
      return;
    }
    if (_liveReports && o.method == 'GET' && o.path == ApiEndpoints.lookup) {
      handler.resolve(Response<dynamic>(requestOptions: o, statusCode: 200, data: <String, dynamic>{'reports': 0}));
      return;
    }
    handler.next(err);
  }

  Map<String, dynamic> _body(RequestOptions o) =>
      o.data is Map ? Map<String, dynamic>.from(o.data as Map) : <String, dynamic>{};

  Map<String, dynamic> _offlineScan(Map<String, dynamic> body) =>
      MockScanAnalyzer.analyze(body['message'] as String? ?? '', body['sender'] as String?);

  void _ok(RequestInterceptorHandler handler, RequestOptions options, Object? data) {
    handler.resolve(Response<dynamic>(requestOptions: options, statusCode: 200, data: data));
  }

  void _fail(RequestInterceptorHandler handler, RequestOptions options, int status) {
    handler.reject(
      DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(requestOptions: options, statusCode: status),
      ),
    );
  }
}