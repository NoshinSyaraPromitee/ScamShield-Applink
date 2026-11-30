import 'dart:convert';

import 'package:flutter/services.dart';

/// The Scam Simulator lessons shipped inside the app: a copy of
/// content/lessons.json (edit that file, then copy it here). Used by the demo
/// mock and as the offline fallback when the backend can't be reached.
const bundledLessonsAsset = 'assets/data/lessons.json';

Future<List<dynamic>> loadBundledLessons() async {
  final raw = await rootBundle.loadString(bundledLessonsAsset);
  return (jsonDecode(raw) as Map<String, dynamic>)['lessons'] as List<dynamic>;
}
