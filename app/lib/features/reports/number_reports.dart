import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/network/api_endpoints.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/features/pay_check/domain/pay_check.dart';

/// Scam-number reports: "Report this number" and the "Reported by N people"
/// warning. The backend only reveals a count from 3 different reporters in
/// the last 30 days; below that (or offline) the warning simply stays hidden.
const reportWarnAt = 3;

enum ReportOutcome { sent, badNumber, tooMany, failed }

class ReportReply {
  const ReportReply(this.outcome, [this.count = 0]);

  final ReportOutcome outcome;
  final int count;
}

/// First Bangladeshi mobile number in [text] (01XXXXXXXXX), or null.
String? firstBdNumber(String? text) {
  if (text == null) return null;
  for (final m in RegExp(r'(?:\+?88)?0?1[3-9][0-9]{2}[\s-]?[0-9]{3}[\s-]?[0-9]{3}').allMatches(text)) {
    final n = normalizePayNumber(m[0]!);
    if (isBdMobile(n)) return n;
  }
  final whole = normalizePayNumber(text);
  return isBdMobile(whole) ? whole : null;
}

class NumberReportsApi {
  NumberReportsApi(this._dio);

  final Dio _dio;

  /// Different reporters in the last 30 days (0 below the threshold or offline).
  Future<int> lookup(String number) async {
    final n = normalizePayNumber(number);
    if (!isBdMobile(n)) return 0;
    try {
      final r = await _dio.get<Map<String, dynamic>>(ApiEndpoints.lookup, queryParameters: {'number': n});
      return (r.data?['reports'] as num?)?.toInt() ?? 0;
    } catch (_) {
      return 0; // never guess a warning
    }
  }

  Future<ReportReply> report(String number) async {
    final n = normalizePayNumber(number);
    if (!isBdMobile(n)) return const ReportReply(ReportOutcome.badNumber);
    try {
      final r = await _dio.post<Map<String, dynamic>>(ApiEndpoints.report, data: {'number': n});
      return ReportReply(ReportOutcome.sent, (r.data?['reports'] as num?)?.toInt() ?? 0);
    } on DioException catch (e) {
      final data = e.response?.data;
      final err = data is Map ? data['error'] : null;
      if (err == 'too_many_reports') return const ReportReply(ReportOutcome.tooMany);
      if (err == 'bad_number') return const ReportReply(ReportOutcome.badNumber);
      return const ReportReply(ReportOutcome.failed);
    } catch (_) {
      return const ReportReply(ReportOutcome.failed);
    }
  }
}

final numberReportsProvider = Provider<NumberReportsApi>((ref) => NumberReportsApi(getIt<Dio>()));

final reportCountProvider = FutureProvider.autoDispose.family<int, String>(
  (ref, number) => ref.watch(numberReportsProvider).lookup(number),
);

/// Red banner shown only when 3+ different people reported [number].
class ReportedWarning extends ConsumerWidget {
  const ReportedWarning({super.key, required this.number, required this.bn});

  final String? number;
  final bool bn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = normalizePayNumber(number ?? '');
    if (!isBdMobile(n)) return const SizedBox.shrink();
    final count = ref.watch(reportCountProvider(n)).value ?? 0;
    if (count < reportWarnAt) return const SizedBox.shrink();

    final text = Theme.of(context).textTheme;
    final shown = localDigits('$count', bn ? 'bn' : 'en');
    final shownNumber = localDigits(n, bn ? 'bn' : 'en');
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.dangerSoft,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.danger, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.campaign_rounded, color: AppColors.danger, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    bn ? '$shownNumber \u09A8\u09AE\u09CD\u09AC\u09B0\u099F\u09BF $shown \u099C\u09A8 \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE \u09B9\u09BF\u09B8\u09C7\u09AC\u09C7 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8' : '$n was reported as a scam by $count people',
                    style: text.titleMedium?.copyWith(color: AppColors.dangerDeep),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              bn
                  ? '\u0997\u09A4 \u09E9\u09E6 \u09A6\u09BF\u09A8\u09C7 \u0986\u09B2\u09BE\u09A6\u09BE \u0986\u09B2\u09BE\u09A6\u09BE \u09AC\u09CD\u09AF\u09AC\u09B9\u09BE\u09B0\u0995\u09BE\u09B0\u09C0 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8\u0964 \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09AC\u09C7\u09A8 \u09A8\u09BE, \u0995\u09CB\u09A8\u09CB \u0995\u09CB\u09A1 \u09A6\u09C7\u09AC\u09C7\u09A8 \u09A8\u09BE\u0964'
                  : "Different users reported it in the last 30 days. Don't send money or share any code.",
              style: text.bodyLarge,
            ),
            const SizedBox(height: 6),
            Text(
              bn ? '\u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F\u0997\u09C1\u09B2\u09CB \u09AC\u09CD\u09AF\u09AC\u09B9\u09BE\u09B0\u0995\u09BE\u09B0\u09C0\u09A6\u09C7\u09B0 \u09A6\u09C7\u0993\u09AF\u09BC\u09BE; ScamShield \u09A8\u09BF\u099C\u09C7 \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C7\u09A8\u09BF\u0964' : 'Reports come from ScamShield users; we have not verified them.',
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Report this number" button; opens a short form.
class ReportNumberButton extends StatelessWidget {
  const ReportNumberButton({super.key, required this.bn, this.initialNumber});

  final bool bn;
  final String? initialNumber;

  @override
  Widget build(BuildContext context) {
    return BigButton(
      label: bn ? '\u098F\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C1\u09A8' : 'Report this number',
      icon: Icons.flag_rounded,
      tone: ButtonTone.danger,
      outlined: true,
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        backgroundColor: AppColors.paper,
        builder: (_) => _ReportSheet(bn: bn, initialNumber: initialNumber),
      ),
    );
  }
}

class _ReportSheet extends HookConsumerWidget {
  const _ReportSheet({required this.bn, this.initialNumber});

  final bool bn;
  final String? initialNumber;

  String _message(ReportReply r) => switch (r.outcome) {
        ReportOutcome.sent when r.count >= reportWarnAt => bn
            ? '\u09A7\u09A8\u09CD\u09AF\u09AC\u09BE\u09A6\u0964 \u098F\u0996\u09A8 ${localDigits('${r.count}', 'bn')} \u099C\u09A8 \u098F\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0\u099F\u09BF \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8\u0964'
            : 'Thank you. ${r.count} people have now reported this number.',
        ReportOutcome.sent => bn
            ? '\u09A7\u09A8\u09CD\u09AF\u09AC\u09BE\u09A6, \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u09A8\u09C7\u0993\u09AF\u09BC\u09BE \u09B9\u09AF\u09BC\u09C7\u099B\u09C7\u0964 \u09E9 \u099C\u09A8 \u0986\u09B2\u09BE\u09A6\u09BE \u09AE\u09BE\u09A8\u09C1\u09B7 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09B2\u09C7 \u0985\u09A8\u09CD\u09AF\u09A6\u09C7\u09B0 \u09B8\u09A4\u09B0\u09CD\u0995 \u0995\u09B0\u09BE \u09B9\u09AC\u09C7\u0964'
            : 'Thank you, your report is saved. Others are warned once 3 different people report it.',
        ReportOutcome.badNumber =>
          bn ? '\u09B8\u09A0\u09BF\u0995 \u09AE\u09CB\u09AC\u09BE\u0987\u09B2 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09A8, \u09AF\u09C7\u09AE\u09A8 01XXXXXXXXX\u0964' : 'Enter a mobile number like 01XXXXXXXXX.',
        ReportOutcome.tooMany =>
          bn ? '\u0986\u099C \u0985\u09A8\u09C7\u0995 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8\u0964 \u0995\u09BE\u09B2 \u0986\u09AC\u09BE\u09B0 \u099A\u09C7\u09B7\u09CD\u099F\u09BE \u0995\u09B0\u09C1\u09A8\u0964' : "You've made 5 reports today. Try again tomorrow.",
        ReportOutcome.failed => bn
            ? '\u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB \u09AF\u09BE\u09AF\u09BC\u09A8\u09BF (\u0987\u09A8\u09CD\u099F\u09BE\u09B0\u09A8\u09C7\u099F?)\u0964 SMS-\u098F\u0993 \u09AA\u09BE\u09B0\u09C7\u09A8: 21213-\u098F \u09B2\u09BF\u0996\u09C1\u09A8 scam report 01XXXXXXXXX'
            : "Couldn't send the report (no internet?). You can also SMS: scam report 01XXXXXXXXX to 21213.",
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final number = useTextEditingController(text: initialNumber ?? '');
    useListenable(number);
    final focus = useFocusNode();
    useListenable(focus);
    final sure = useState(false);
    final busy = useState(false);
    final error = useState<String?>(null);

    Future<void> send() async {
      final api = ref.read(numberReportsProvider);
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      busy.value = true;
      final reply = await api.report(number.text);
      busy.value = false;
      if (reply.outcome == ReportOutcome.badNumber) {
        error.value = _message(reply);
        return;
      }
      if (reply.outcome == ReportOutcome.sent) ref.invalidate(reportCountProvider(normalizePayNumber(number.text)));
      navigator.pop();
      messenger.showSnackBar(SnackBar(content: Text(_message(reply))));
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(bn ? '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u0995\u09C7\u09B0 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C1\u09A8' : 'Report a scam number', style: text.headlineSmall),
                ),
                IconButton(
                  tooltip: bn ? '\u0997\u09CB\u09AA\u09A8\u09C0\u09AF\u09BC\u09A4\u09BE' : 'Privacy',
                  icon: Icon(Icons.help_outline_rounded, color: AppColors.neel),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      icon: Icon(Icons.lock_rounded, color: AppColors.neel),
                      content: Text(bn
                  ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09A8\u09BE\u09AE \u09AC\u09BE \u09A8\u09AE\u09CD\u09AC\u09B0 \u0995\u09BE\u0989\u0995\u09C7 \u09A6\u09C7\u0996\u09BE\u09A8\u09CB \u09B9\u09AF\u09BC \u09A8\u09BE\u0964 \u098F\u0995\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09E9 \u099C\u09A8 \u0986\u09B2\u09BE\u09A6\u09BE \u09AE\u09BE\u09A8\u09C1\u09B7 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09B2\u09C7 \u09A4\u09AC\u09C7\u0987 \u0985\u09A8\u09CD\u09AF\u09B0\u09BE \u09B8\u09A4\u09B0\u09CD\u0995\u09AC\u09BE\u09B0\u09CD\u09A4\u09BE \u09A6\u09C7\u0996\u09AC\u09C7\u0964 \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u09E9\u09E6 \u09A6\u09BF\u09A8 \u09AA\u09B0 \u09AE\u09C1\u099B\u09C7 \u09AF\u09BE\u09AF\u09BC\u0964'
                  : "Your name and number are never shown. Others see a warning only after 3 different people report the same number. Reports expire after 30 days.", style: text.bodyLarge),
                      actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK'))],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: number,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9+\\- \u09E6-\u09EF]'))],
              onChanged: (_) => error.value = null,
              decoration: InputDecoration(
                labelText: bn ? '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u0995\u09C7\u09B0 \u09A8\u09AE\u09CD\u09AC\u09B0' : "Scammer's number",
                hintText: '01XXXXXXXXX',
                prefixIcon: const Icon(Icons.phone_rounded),
                errorText: error.value,
              ),
              focusNode: focus,
            ),
            NumberHint(show: focus.hasFocus && !isFullBdNumber(number.text), text: bn ? numberHintBn : numberHintEn),
            const SizedBox(height: 4),
            // Reports never carry a name: the switch shows that, it cannot be turned off.
            SwitchListTile(
              value: true,
              onChanged: null,
              contentPadding: EdgeInsets.zero,
              secondary: Icon(Icons.visibility_off_rounded, color: AppColors.neel),
              title: Text(bn ? '\u0986\u09AE\u09BE\u09B0 \u09A8\u09BE\u09AE \u09B2\u09C1\u0995\u09BE\u09A8' : 'Hide my name', style: text.bodyLarge),
            ),
            CheckboxListTile(
              value: sure.value,
              onChanged: (v) => sure.value = v ?? false,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                bn ? '\u098F\u0987 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A5\u09C7\u0995\u09C7 \u0986\u09AE\u09BF \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE\u09B0 \u0995\u09B2 \u09AC\u09BE \u09AE\u09C7\u09B8\u09C7\u099C \u09AA\u09C7\u09AF\u09BC\u09C7\u099B\u09BF' : 'I got a scam call or message from this number',
                style: text.bodyLarge,
              ),
            ),
            const SizedBox(height: 12),
            BigButton(
              label: bn ? '\u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u09AA\u09BE\u09A0\u09BE\u09A8' : 'Send report',
              icon: Icons.flag_rounded,
              tone: ButtonTone.danger,
              busy: busy.value,
              onPressed: (sure.value && number.text.trim().isNotEmpty && !busy.value) ? send : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// True once [s] holds a full Bangladeshi mobile number.
bool isFullBdNumber(String s) => RegExp(r'^01[3-9][0-9]{8}$').hasMatch(normalizePayNumber(s));

const numberHintEn = 'With the number we can show if others report it, and catch "official" calls from personal numbers.';
const numberHintBn = '\u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09B2\u09C7 \u09A6\u09C7\u0996\u09BE\u09AC \u0985\u09A8\u09CD\u09AF\u09B0\u09BE \u098F\u099F\u09BF \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8 \u0995\u09BF \u09A8\u09BE, \u0986\u09B0 \u09AC\u09CD\u09AF\u0995\u09CD\u09A4\u09BF\u0997\u09A4 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A5\u09C7\u0995\u09C7 "\u0985\u09AB\u09BF\u09B8\u09BF\u09AF\u09BC\u09BE\u09B2" \u0995\u09B2 \u09A7\u09B0\u09A4\u09C7 \u09AA\u09BE\u09B0\u09AC\u0964';

/// A small tip under a number field: shown while typing, gone once the number is complete.
class NumberHint extends StatelessWidget {
  const NumberHint({super.key, required this.show, required this.text});

  final bool show;
  final String text;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      child: !show
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: AppColors.neelSoft, borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 20, color: AppColors.neel),
                  const SizedBox(width: 8),
                  Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
                ],
              ),
            ),
    );
  }
}
