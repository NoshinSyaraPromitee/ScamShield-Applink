import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/router/routes.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/app_page.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/core/widgets/error_view.dart';
import 'package:scamshield/core/widgets/shimmers.dart';
import 'package:scamshield/features/pay_check/domain/pay_check.dart';
import 'package:scamshield/features/pay_check/presentation/pay_check_provider.dart';
import 'package:scamshield/features/reports/number_reports.dart';

/// "Before you pay": number + yes/no questions -> warning level with reasons,
/// plus the crowd warning when 3+ people reported the number.
class PayCheckScreen extends HookConsumerWidget {
  const PayCheckScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final contentAsync = ref.watch(payCheckContentProvider);
    final number = useTextEditingController();
    useListenable(number);
    final answers = useState<Map<String, bool>>(const {});
    final verdict = useState<PayVerdict?>(null);

    final PayCheckContent? content = switch (contentAsync) {
      AsyncData(:final value) => value,
      _ => null,
    };

    void answer(String id, bool yes) {
      answers.value = {...answers.value, id: yes};
      verdict.value = null;
    }

    void reset() {
      number.clear();
      answers.value = const {};
      verdict.value = null;
    }

    final ready = content != null &&
        number.text.trim().isNotEmpty &&
        content.questions.every((q) => answers.value.containsKey(q.id));

    final v = verdict.value;
    final intro = bn
        ? '\u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB\u09B0 \u0986\u0997\u09C7 \u09E9\u09E6 \u09B8\u09C7\u0995\u09C7\u09A8\u09CD\u09A1 \u09B8\u09AE\u09AF\u09BC \u09A8\u09BF\u09AF\u09BC\u09C7 \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8\u0964 \u09B8\u09A8\u09CD\u09A6\u09C7\u09B9 \u09B9\u09B2\u09C7 \u09A5\u09BE\u09AE\u09C1\u09A8\u0964'
        : 'Take 30 seconds to check before you send money. If in doubt, stop.';
    final speak = (v == null || content == null)
        ? intro
        : [content.verdictTitle(v.risk, bn), ...v.reasons, content.verdictAdvice(v.risk, bn)].join(' ');

    return AppPage(
      title: bn ? '\u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB\u09B0 \u0986\u0997\u09C7' : 'Before you pay',
      speakText: speak,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: AppColors.neel, borderRadius: BorderRadius.circular(24)),
            child: Row(
              children: [
                const Icon(Icons.payments_rounded, color: Colors.white, size: 36),
                const SizedBox(width: 14),
                Expanded(child: Text(intro, style: text.bodyLarge?.copyWith(color: Colors.white))),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(bn ? '\u0995\u09CB\u09A8 \u09A8\u09AE\u09CD\u09AC\u09B0\u09C7 \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u099A\u09CD\u099B\u09C7\u09A8?' : 'Which number are you sending money to?', style: text.titleLarge),
          const SizedBox(height: 10),
          TextField(
            controller: number,
            keyboardType: TextInputType.phone,
            style: text.headlineSmall,
            onChanged: (_) => verdict.value = null,
            decoration: InputDecoration(
              hintText: '01XXXXXXXXX',
              filled: true,
              fillColor: AppColors.paper,
              prefixIcon: const Icon(Icons.phone_rounded, size: 30),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
          const SizedBox(height: 24),
          if (content == null)
            contentAsync.hasError
                ? ErrorView(error: contentAsync.error!, onRetry: () => ref.invalidate(payCheckContentProvider))
                : const ListShimmer(count: 4, itemHeight: 120, padding: EdgeInsets.zero)
          else ...[
            for (final (i, q) in content.questions.indexed)
              _QuestionCard(
                index: i + 1,
                question: q.text(bn),
                value: answers.value[q.id],
                yes: bn ? '\u09B9\u09CD\u09AF\u09BE\u0981' : 'Yes',
                no: bn ? '\u09A8\u09BE' : 'No',
                onAnswer: (yes) => answer(q.id, yes),
              ),
            const SizedBox(height: 8),
            BigButton(
              label: bn ? '\u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8' : 'Check',
              icon: Icons.shield_rounded,
              onPressed: ready ? () => verdict.value = evaluatePay(content, number.text, answers.value, inBangla: bn) : null,
            ),
            if (v != null) ...[
              const SizedBox(height: 24),
              ReportedWarning(number: number.text, bn: bn),
              _VerdictCard(
                risk: v.risk,
                title: content.verdictTitle(v.risk, bn),
                reasons: v.reasons,
                advice: content.verdictAdvice(v.risk, bn),
              ),
              const SizedBox(height: 16),
              if (v.risk != PayRisk.low) ...[
                BigButton(
                  label: bn ? '\u0986\u09AE\u09BF \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BF\u09AF\u09BC\u09C7 \u09AB\u09C7\u09B2\u09C7\u099B\u09BF' : 'I already sent the money',
                  icon: Icons.sos_rounded,
                  tone: ButtonTone.danger,
                  outlined: true,
                  onPressed: () => context.push(Routes.emergency),
                ),
                const SizedBox(height: 12),
                ReportNumberButton(bn: bn, initialNumber: number.text),
                const SizedBox(height: 12),
              ],
              BigButton(
                label: bn ? '\u0986\u09B0\u09C7\u0995\u099F\u09BF \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8' : 'Check another',
                icon: Icons.restart_alt_rounded,
                outlined: true,
                onPressed: reset,
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.value,
    required this.yes,
    required this.no,
    required this.onAnswer,
  });

  final int index;
  final String question;
  final bool? value;
  final String yes;
  final String no;
  final ValueChanged<bool> onAnswer;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: value == null ? AppColors.line : AppColors.neel, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$index. $question', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: BigButton(
                  label: yes,
                  tone: ButtonTone.danger,
                  outlined: value != true,
                  onPressed: () => onAnswer(true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: BigButton(
                  label: no,
                  tone: ButtonTone.safe,
                  outlined: value != false,
                  onPressed: () => onAnswer(false),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _VerdictCard extends StatelessWidget {
  const _VerdictCard({required this.risk, required this.title, required this.reasons, required this.advice});

  final PayRisk risk;
  final String title;
  final List<String> reasons;
  final String advice;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Low risk is indigo, never green: "no warning signs" is not "safe".
    final (accent, deep, soft, icon) = switch (risk) {
      PayRisk.high => (AppColors.danger, AppColors.dangerDeep, AppColors.dangerSoft, Icons.gpp_bad_rounded),
      PayRisk.medium => (AppColors.caution, AppColors.cautionDeep, AppColors.cautionSoft, Icons.warning_amber_rounded),
      PayRisk.low => (AppColors.neel, AppColors.neelDeep, AppColors.neelSoft, Icons.info_outline_rounded),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: accent, width: 2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 40, color: accent),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: text.headlineSmall?.copyWith(color: deep))),
              ],
            ),
            const SizedBox(height: 14),
            for (final r in reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Icon(Icons.circle, size: 10, color: deep),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(r, style: text.bodyLarge)),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            Text(advice, style: text.titleMedium?.copyWith(color: deep)),
          ],
        ),
      ),
    );
  }
}