import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../domain/pay_check.dart';

/// Loads the bundled Before You Pay questions (works offline).
final payCheckContentProvider = FutureProvider<PayCheckContent>((ref) async {
  final raw = (await rootBundle.loadString('assets/data/before_you_pay.json')).replaceFirst('\uFEFF', '');
  return PayCheckContent.fromJson(jsonDecode(raw) as Map<String, dynamic>);
});