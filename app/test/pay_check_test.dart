import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scamshield/features/pay_check/domain/pay_check.dart';

void main() {
  final content = PayCheckContent.fromJson(
    jsonDecode(File('assets/data/before_you_pay.json').readAsStringSync().replaceFirst('\uFEFF', ''))
        as Map<String, dynamic>,
  );
  final allNo = {for (final q in content.questions) q.id: false};

  test('no yes answers -> low, never "safe"', () {
    final v = evaluatePay(content, '01712345678', allNo, inBangla: false);
    expect(v.risk, PayRisk.low);
    expect(content.verdictAdvice(PayRisk.low, false).toLowerCase(), contains('does not mean it is safe'));
  });

  test('one warning sign -> medium; +880 format is understood', () {
    final v = evaluatePay(content, '+880 1712-345678', {...allNo, 'contacted_first': true}, inBangla: false);
    expect(v.risk, PayRisk.medium);
  });

  test('asked for a code -> always high', () {
    final v = evaluatePay(content, '01712345678', {...allNo, 'asked_code': true}, inBangla: false);
    expect(v.risk, PayRisk.high);
  });

  test('claims to be official but uses a personal number -> high with that reason', () {
    final v = evaluatePay(content, '01712345678', {...allNo, 'claims_authority': true}, inBangla: false);
    expect(v.risk, PayRisk.high);
    expect(v.reasons.join(' '), contains('personal mobile number'));
  });

  test('official helpline number is recognised', () {
    final v = evaluatePay(content, '16247', allNo, inBangla: false);
    expect(v.reasons.join(' '), contains('bKash helpline'));
  });
}