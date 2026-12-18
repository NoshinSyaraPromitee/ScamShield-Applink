import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/core/network/mock/mock_scan_analyzer.dart';

/// The offline rules must give the same answer as the backend. The expected
/// answers were written by the Go rules (backend: `go run ./cmd/offlinegolden`)
/// for every message in backend/testdata plus a few edge cases.
void main() {
  final samples = (jsonDecode(File('test/fixtures/offline_rules_golden.json').readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();

  test('golden file is not empty', () => expect(samples.length, greaterThan(250)));

  for (final (i, s) in samples.indexed) {
    final message = s['message'] as String;
    final want = s['want'] as Map<String, dynamic>;
    final label = message.length > 60 ? '${message.substring(0, 60)}...' : message;
    test('#$i $label', () {
      final got = MockScanAnalyzer.analyze(message, s['sender'] as String);
      expect(got['risk'], want['risk']);
      expect(got['score'] as double, closeTo((want['score'] as num).toDouble(), 1e-9));
      expect(got['reasons'], want['reasons']);
      expect(got['highlights'], want['highlights']);
    });
  }
}
