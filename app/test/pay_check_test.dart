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

  test('invalid number with no yes answers -> medium, not "no warning signs"', () {
    for (final n in ['12345', '0171234', 'abc']) {
      final v = evaluatePay(content, n, allNo, inBangla: false);
      expect(v.risk, PayRisk.medium, reason: n);
      expect(v.reasons.join(' '), contains('valid Bangladeshi mobile number'), reason: n);
    }
  });

  test('number without the leading 0, and Bangla digits, are understood', () {
    expect(normalizePayNumber('1712345678'), '01712345678');
    expect(normalizePayNumber('০১৭১২৩৪৫৬৭৮'), '01712345678');
    expect(normalizePayNumber('+৮৮০ ১৭১২-৩৪৫৬৭৮'), '01712345678');
    expect(evaluatePay(content, '1712345678', allNo, inBangla: false).risk, PayRisk.low);
  });

  test('a prize/job promise does not claim "they say they are official"', () {
    final v = evaluatePay(content, '01712345678', {...allNo, 'promises_reward': true}, inBangla: false);
    expect(v.risk, PayRisk.medium);
    expect(v.reasons.join(' '), isNot(contains('personal mobile number')));
  });

  test('official helpline + asked for a code -> high, and says it is not a payment number', () {
    final v = evaluatePay(content, '16247', {...allNo, 'asked_code': true}, inBangla: false);
    expect(v.risk, PayRisk.high);
    expect(v.reasons.join(' '), contains('not a payment number'));
  });

  test('official helpline number is recognised', () {
    final v = evaluatePay(content, '16247', allNo, inBangla: false);
    expect(v.reasons.join(' '), contains('bKash helpline'));
  });
}