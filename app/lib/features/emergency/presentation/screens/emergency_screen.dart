import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/app_page.dart';
import 'package:scamshield/core/widgets/big_tile.dart';
import 'package:scamshield/core/widgets/error_view.dart';
import 'package:scamshield/core/widgets/shimmers.dart';
import 'package:scamshield/features/emergency/presentation/controllers/helplines_provider.dart';
import 'package:scamshield/features/emergency/presentation/widgets/recovery_panel.dart';
import 'package:scamshield/features/reports/number_reports.dart';
import 'package:scamshield/features/emergency_tree/domain/emergency_tree.dart';
import 'package:scamshield/features/emergency_tree/presentation/emergency_tree_provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// "I've been scammed": walks the fixed, offline emergency tree
/// (assets/data/emergency_tree.json) one question at a time, then shows a
/// tick-off checklist, an incident report to copy, Notify family, helplines
/// and the nearest police station.
class EmergencyScreen extends HookConsumerWidget {
  const EmergencyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final lang = ref.watch(settingsControllerProvider).languageCode;
    final bn = lang == 'bn';

    final treeAsync = ref.watch(emergencyTreeProvider);
    final helplines = ref.watch(helplinesProvider);
    final path = useState<List<String>>(const []);

    final EmergencyTree? tree = switch (treeAsync) {
      AsyncData(:final value) => value,
      _ => null,
    };
    final stack = path.value.isEmpty && tree != null ? [tree.root] : path.value;
    final TreeNode? node = tree?.node(stack.last);

    // Ticks for the current end node; the checklist saves them, the report reads them.
    final checked = useState<Set<int>>(const {});
    final endId = (node != null && node.end) ? node.id : null;
    useEffect(() {
      if (endId != null) checked.value = RecoveryChecklist.load(endId);
      return null;
    }, [endId]);

    // "I shared an OTP or PIN > Mobile banking" style summary of the answers given.
    String whatHappened() {
      if (tree == null) return '';
      final labels = <String>[];
      for (var i = 0; i + 1 < stack.length; i++) {
        final from = tree.node(stack[i]);
        for (final o in from.options) {
          if (o.next == stack[i + 1]) labels.add(o.label(bn));
        }
      }
      return labels.join(' > ');
    }

    void go(String id) => path.value = [...stack, id];
    void back() => path.value = stack.sublist(0, stack.length - 1);
    void restart() => path.value = const [];

    final speakText = node == null
        ? l.emergencyCalm
        : node.end
            ? [l.stepsTitle, ...node.steps(bn)].join(' ')
            : '${l.emergencyCalm} ${node.question(bn)}';

    return PopScope(
      canPop: stack.length <= 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back();
      },
      child: AppPage(
        title: l.emergencyTitle,
        speakText: speakText,
        // Not a ListView: the report fields must keep their text when scrolled off screen.
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: AppColors.neel, borderRadius: BorderRadius.circular(24)),
              child: Row(
                children: [
                  const Icon(Icons.favorite_rounded, color: Colors.white, size: 36),
                  const SizedBox(width: 14),
                  Expanded(child: Text(l.emergencyCalm, style: text.bodyLarge?.copyWith(color: Colors.white))),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SosBar(bn: bn),
            const SizedBox(height: 20),
            if (stack.length > 1)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: back,
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: Text(bn ? '\u09AA\u09C7\u099B\u09A8\u09C7 \u09AF\u09BE\u09A8' : 'Back'),
                ),
              ),
            if (tree == null || node == null)
              treeAsync.hasError
                  ? ErrorView(error: treeAsync.error!, onRetry: () => ref.invalidate(emergencyTreeProvider))
                  : const ListShimmer(count: 4, itemHeight: 84, padding: EdgeInsets.zero)
            else if (!node.end) ...[
              Text(node.question(bn), style: text.headlineMedium),
              const SizedBox(height: 12),
              for (final o in node.options)
                Padding(
                  key: ValueKey('${node.id}-${o.key}'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: BigTile(
                    icon: _iconFor(o.next),
                    title: o.label(bn),
                    selected: false,
                    onTap: () => go(o.next),
                  ),
                ),
            ] else ...[
              RecoveryChecklist(
                key: ValueKey('check-${node.id}'),
                nodeId: node.id,
                steps: node.steps(bn),
                bn: bn,
                languageCode: lang,
                onChanged: (v) => checked.value = v,
              ),
              const SizedBox(height: 16),
              IncidentReportCard(
                key: ValueKey('report-${node.id}'),
                bn: bn,
                whatHappened: whatHappened(),
                steps: node.steps(bn),
                checked: checked.value,
              ),
              const SizedBox(height: 16),
              ReportNumberButton(bn: bn),
              const SizedBox(height: 24),
              Text(l.helplinesTitle, style: text.titleLarge),
              const SizedBox(height: 12),
              for (final h in tree.hotlinesFor(node))
                _HelplineTile(name: h.name(bn), number: h.number, hours: h.hours, languageCode: lang),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: openNearestPolice,
                icon: const Icon(Icons.map_rounded),
                label: Text(bn ? '\u0997\u09C1\u0997\u09B2 \u09AE\u09CD\u09AF\u09BE\u09AA\u09C7 \u0995\u09BE\u099B\u09C7\u09B0 \u09A5\u09BE\u09A8\u09BE \u0996\u09C1\u0981\u099C\u09C1\u09A8' : 'Find nearest police station'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                onPressed: restart,
                icon: const Icon(Icons.restart_alt_rounded),
                label: Text(bn ? '\u0986\u09AC\u09BE\u09B0 \u09B6\u09C1\u09B0\u09C1 \u0995\u09B0\u09C1\u09A8' : 'Start again'),
              ),
            ],
            if (node != null && !node.end) ...[
              const SizedBox(height: 28),
              Text(l.helplinesTitle, style: text.titleLarge),
              const SizedBox(height: 12),
              switch (helplines) {
                AsyncData(:final value) => Column(
                    children: [
                      for (final h in value) _HelplineTile(name: h.name(lang), number: h.number, languageCode: lang),
                    ],
                  ),
                AsyncError(:final error) => ErrorView(error: error, onRetry: () => ref.invalidate(helplinesProvider)),
                _ => const ListShimmer(count: 3, itemHeight: 84, padding: EdgeInsets.zero),
              },
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(Icons.photo_camera_rounded, color: AppColors.muted),
                const SizedBox(width: 10),
                Expanded(child: Text(l.keepEvidence, style: text.bodyMedium)),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(String next) => switch (next) {
        'otp' => Icons.password_rounded,
        'otp_mfs' => Icons.account_balance_wallet_rounded,
        'otp_bank' => Icons.credit_card_rounded,
        'money' => Icons.payments_rounded,
        'call' => Icons.phone_in_talk_rounded,
        'link' => Icons.link_rounded,
        'hacked' => Icons.lock_open_rounded,
        'threat' => Icons.report_rounded,
        _ => Icons.help_outline_rounded,
      };
}

class _HelplineTile extends StatelessWidget {
  const _HelplineTile({required this.name, required this.number, required this.languageCode, this.hours});

  final String name;
  final String number;
  final String? hours;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final dial = number.replaceAll(RegExp(r'[^0-9+]'), '');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line, width: 2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: text.titleMedium),
                Text(
                  localDigits(number, languageCode),
                  style: text.bodyLarge?.copyWith(color: AppColors.muted),
                ),
                if (hours != null)
                  Text(
                    hours!,
                    style: text.bodySmall?.copyWith(color: AppColors.muted),
                  ),
              ],
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.safe,
              minimumSize: const Size(120, 60),
            ),
            onPressed: dial.isEmpty
                ? null
                : () => launchUrl(Uri(scheme: 'tel', path: dial)),
            icon: const Icon(Icons.phone_rounded, size: 26),
            label: Text(l.call),
          ),
        ],
      ),
    );
  }
}