import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/speak_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Today's scam alert": one short safety tip a day from
/// assets/data/scam_alerts.json, shown as a pop-up the first time Home opens each day.
class ScamAlert {
  const ScamAlert({
    required this.id,
    required this.icon,
    required this.titleEn,
    required this.titleBn,
    required this.bodyEn,
    required this.bodyBn,
  });

  factory ScamAlert.fromJson(Map<String, dynamic> j) => ScamAlert(
        id: j['id'] as String,
        icon: j['icon'] as String? ?? '',
        titleEn: j['title_en'] as String,
        titleBn: j['title_bn'] as String,
        bodyEn: j['body_en'] as String,
        bodyBn: j['body_bn'] as String,
      );

  final String id;
  final String icon;
  final String titleEn;
  final String titleBn;
  final String bodyEn;
  final String bodyBn;

  String title(bool bn) => bn ? titleBn : titleEn;
  String body(bool bn) => bn ? bodyBn : bodyEn;

  IconData get iconData => switch (icon) {
        'lock' => Icons.lock_rounded,
        'money' => Icons.currency_exchange_rounded,
        'work' => Icons.work_rounded,
        'gift' => Icons.card_giftcard_rounded,
        'chat' => Icons.forum_rounded,
        'link' => Icons.link_off_rounded,
        'police' => Icons.local_police_rounded,
        _ => Icons.campaign_rounded,
      };
}

final scamAlertsProvider = FutureProvider<List<ScamAlert>>((ref) async {
  final raw = await rootBundle.loadString('assets/data/scam_alerts.json');
  final j = jsonDecode(raw.replaceFirst('\uFEFF', '')) as Map<String, dynamic>;
  return (j['alerts'] as List).map((e) => ScamAlert.fromJson(e as Map<String, dynamic>)).toList();
});

String _today() {
  final n = DateTime.now();
  return '${n.year}-${n.month}-${n.day}';
}

/// Same alert all day, a different one each day.
ScamAlert alertForToday(List<ScamAlert> alerts) {
  final n = DateTime.now();
  final dayOfYear = n.difference(DateTime(n.year)).inDays;
  return alerts[dayOfYear % alerts.length];
}

/// Shows today's alert, unless it was already shown today (or [force] is true).
Future<void> showScamAlert(BuildContext context, WidgetRef ref, {required bool bn, bool force = false}) async {
  final prefs = getIt<SharedPreferences>();
  if (!force && prefs.getString(PrefKeys.lastAlertDay) == _today()) return;
  final List<ScamAlert> alerts;
  try {
    alerts = await ref.read(scamAlertsProvider.future);
  } catch (_) {
    return; // No alert is better than an error pop-up.
  }
  if (alerts.isEmpty || !context.mounted) return;
  await prefs.setString(PrefKeys.lastAlertDay, _today());
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => ScamAlertDialog(alert: alertForToday(alerts), bn: bn),
  );
}

class ScamAlertDialog extends StatelessWidget {
  const ScamAlertDialog({super.key, required this.alert, required this.bn});

  final ScamAlert alert;
  final bool bn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Dialog(
      backgroundColor: AppColors.paper,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: AppColors.cautionSoft, borderRadius: BorderRadius.circular(12)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.campaign_rounded, size: 20, color: AppColors.cautionDeep),
                      const SizedBox(width: 6),
                      Text(
                        bn ? '\u0986\u099C\u0995\u09C7\u09B0 \u09B8\u09A4\u09B0\u09CD\u0995\u09AC\u09BE\u09B0\u09CD\u09A4\u09BE' : "Today's scam alert",
                        style: text.bodySmall?.copyWith(color: AppColors.cautionDeep, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                SpeakButton(text: '${alert.title(bn)}. ${alert.body(bn)}'),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: AppColors.neelSoft, borderRadius: BorderRadius.circular(20)),
              child: Icon(alert.iconData, size: 36, color: AppColors.neel),
            ),
            const SizedBox(height: 14),
            Text(alert.title(bn), style: text.titleLarge),
            const SizedBox(height: 8),
            Text(alert.body(bn), style: text.bodyLarge?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(bn ? '\u09AC\u09C1\u099D\u09C7\u099B\u09BF' : 'Got it'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}