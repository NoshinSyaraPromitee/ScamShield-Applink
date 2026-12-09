/// Before You Pay: a fixed, offline check before sending money.
/// It never says a number is safe; "low" only means no warning signs.
enum PayRisk { high, medium, low }

class PayQuestion {
  const PayQuestion({
    required this.id,
    required this.weight,
    required this.forcesHigh,
    required this.en,
    required this.bn,
    required this.reasonEn,
    required this.reasonBn,
  });

  factory PayQuestion.fromJson(Map<String, dynamic> j) => PayQuestion(
        id: j['id'] as String,
        weight: (j['weight'] as num?)?.toInt() ?? 1,
        forcesHigh: j['forces_high'] as bool? ?? false,
        en: j['en'] as String,
        bn: j['bn'] as String,
        reasonEn: j['reason_en'] as String,
        reasonBn: j['reason_bn'] as String,
      );

  final String id;
  final int weight;
  final bool forcesHigh;
  final String en;
  final String bn;
  final String reasonEn;
  final String reasonBn;

  String text(bool inBangla) => inBangla ? bn : en;
  String reason(bool inBangla) => inBangla ? reasonBn : reasonEn;
}

class PayCheckContent {
  const PayCheckContent({
    required this.officialNumbers,
    required this.questions,
    required this.notes,
    required this.verdicts,
  });

  factory PayCheckContent.fromJson(Map<String, dynamic> j) => PayCheckContent(
        officialNumbers: {
          for (final o in (j['official_numbers'] as List? ?? const []))
            (o as Map<String, dynamic>)['number'] as String: o['name'] as String,
        },
        questions: [
          for (final q in (j['questions'] as List? ?? const [])) PayQuestion.fromJson(q as Map<String, dynamic>),
        ],
        notes: Map<String, String>.from(j['notes'] as Map? ?? const {}),
        verdicts: {
          for (final e in (j['verdicts'] as Map<String, dynamic>? ?? const {}).entries)
            e.key: Map<String, String>.from(e.value as Map),
        },
      );

  final Map<String, String> officialNumbers; // number -> name
  final List<PayQuestion> questions;
  final Map<String, String> notes;
  final Map<String, Map<String, String>> verdicts;

  String note(String key, bool inBangla) => notes['${key}_${inBangla ? 'bn' : 'en'}'] ?? '';
  String verdictTitle(PayRisk r, bool inBangla) => verdicts[r.name]?['title_${inBangla ? 'bn' : 'en'}'] ?? '';
  String verdictAdvice(PayRisk r, bool inBangla) => verdicts[r.name]?['advice_${inBangla ? 'bn' : 'en'}'] ?? '';
}

class PayVerdict {
  const PayVerdict({required this.risk, required this.reasons});

  final PayRisk risk;
  final List<String> reasons;
}

/// Digits only; +880 / 880 prefix becomes 0.
String normalizePayNumber(String input) {
  // Bangla keyboards type ০-৯; turn them into 0-9 before stripping the rest.
  final ascii = input.replaceAllMapped(
    RegExp('[\u09E6-\u09EF]'),
    (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0x09E6 + 0x30),
  );
  var d = ascii.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.startsWith('880') && d.length == 13) d = '0${d.substring(3)}';
  // 1712345678: the leading 0 was left out.
  if (d.length == 10 && d.startsWith('1')) d = '0$d';
  return d;
}

bool isBdMobile(String digits) => RegExp(r'^01[3-9][0-9]{8}$').hasMatch(digits);

/// Scores the answers: any "forces_high" yes, or a score of 3+, is HIGH;
/// 1-2, or a number that isn't a valid mobile or official number, is MEDIUM;
/// 0 is LOW (no warning signs, never "safe").
PayVerdict evaluatePay(
  PayCheckContent c,
  String rawNumber,
  Map<String, bool> answers, {
  required bool inBangla,
}) {
  final number = normalizePayNumber(rawNumber);
  final reasons = <String>[];
  var score = 0;
  var forced = false;
  var invalid = false;

  for (final q in c.questions) {
    if (answers[q.id] == true) {
      score += q.weight;
      forced = forced || q.forcesHigh;
      reasons.add(q.reason(inBangla));
    }
  }

  final official = c.officialNumbers[number];
  if (official != null) {
    reasons.add(c.note('official', inBangla).replaceAll('{name}', official));
  } else if (isBdMobile(number)) {
    if (answers['claims_authority'] == true) {
      score += 1;
      reasons.add(c.note('personal_claims', inBangla));
    }
  } else {
    invalid = true;
    reasons.add(c.note('invalid', inBangla));
  }

  final risk = (forced || score >= 3)
      ? PayRisk.high
      : (score >= 1 || invalid)
          ? PayRisk.medium
          : PayRisk.low;
  return PayVerdict(risk: risk, reasons: reasons);
}