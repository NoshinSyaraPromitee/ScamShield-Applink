import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/router/routes.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/app_page.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/features/scan/presentation/controllers/scan_controller.dart';

/// Check a message, or (forCall) check a call: the user writes or taps what
/// the caller said, and the same scam rules check it. Android doesn't let apps
/// listen to calls, so the user describes the call after it.
class ScanScreen extends HookConsumerWidget {
  const ScanScreen({super.key, this.initialText, this.forCall = false});

  /// Filled in when the user shares a message into ScamShield.
  final String? initialText;
  final bool forCall;

  // (label, text added to the description). Each one matches a detection rule.
  static const _callHintsBn = [
    ('\u0993\u099F\u09BF\u09AA\u09BF/\u09AA\u09BF\u09A8 \u099A\u09C7\u09AF\u09BC\u09C7\u099B\u09C7', '\u0986\u09AE\u09BE\u09B0 \u0993\u099F\u09BF\u09AA\u09BF/\u09AA\u09BF\u09A8 \u099A\u09C7\u09AF\u09BC\u09C7\u099B\u09C7\u0964'),
    ('\u09AC\u09BF\u0995\u09BE\u09B6/\u09AC\u09CD\u09AF\u09BE\u0982\u0995\u09C7\u09B0 \u09B2\u09CB\u0995 \u09AC\u09B2\u099B\u09C7', '\u09A8\u09BF\u099C\u09C7\u0995\u09C7 \u09AC\u09BF\u0995\u09BE\u09B6 \u09AC\u09BE \u09AC\u09CD\u09AF\u09BE\u0982\u0995\u09C7\u09B0 \u09B2\u09CB\u0995 \u09AC\u09B2\u099B\u09C7\u0964'),
    ('\u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u09AC\u09CD\u09B2\u0995 \u09B9\u09AC\u09C7 \u09AC\u09B2\u099B\u09C7', '\u09AC\u09B2\u099B\u09C7 \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u09AC\u09CD\u09B2\u0995 \u09B9\u09AF\u09BC\u09C7 \u09AF\u09BE\u09AC\u09C7, \u0986\u099C\u0987 \u0995\u09B0\u09A4\u09C7 \u09B9\u09AC\u09C7\u0964'),
    ('\u09AA\u09C1\u09B0\u09B8\u09CD\u0995\u09BE\u09B0 \u099C\u09BF\u09A4\u09C7\u099B\u09BF \u09AC\u09B2\u099B\u09C7', '\u09AC\u09B2\u099B\u09C7 \u0986\u09AE\u09BF \u09AA\u09C1\u09B0\u09B8\u09CD\u0995\u09BE\u09B0 \u099C\u09BF\u09A4\u09C7\u099B\u09BF, \u0986\u0997\u09C7 \u09AB\u09BF \u09A6\u09BF\u09A4\u09C7 \u09B9\u09AC\u09C7\u0964'),
    ('\u09AD\u09C1\u09B2 \u0995\u09B0\u09C7 \u099F\u09BE\u0995\u09BE \u0997\u09C7\u099B\u09C7 \u09AC\u09B2\u099B\u09C7', '\u09AC\u09B2\u099B\u09C7 \u09AD\u09C1\u09B2 \u0995\u09B0\u09C7 \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BF\u09AF\u09BC\u09C7\u099B\u09C7, \u09AB\u09C7\u09B0\u09A4 \u09A6\u09BF\u09A4\u09C7 \u09B9\u09AC\u09C7\u0964'),
    ('\u09AA\u09C1\u09B2\u09BF\u09B6/\u099C\u09B0\u09BF\u09AE\u09BE\u09A8\u09BE\u09B0 \u09AD\u09AF\u09BC', '\u09AA\u09C1\u09B2\u09BF\u09B6 \u09AA\u09B0\u09BF\u099A\u09AF\u09BC\u09C7 \u09AC\u09B2\u099B\u09C7 \u099C\u09B0\u09BF\u09AE\u09BE\u09A8\u09BE \u09A8\u09BE \u09A6\u09BF\u09B2\u09C7 \u09AE\u09BE\u09AE\u09B2\u09BE \u09B9\u09AC\u09C7\u0964'),
  ];
  static const _callHintsEn = [
    ('Asked for my OTP/PIN', 'They asked for my OTP/PIN.'),
    ("Said they're from bKash/bank", 'They said they are from bKash or the bank.'),
    ('Said my account will be blocked', 'They said my account will be blocked and I must act immediately.'),
    ('Said I won a prize', 'They said I won a prize but must pay a fee first.'),
    ('Sent money by mistake', 'They said they sent money by mistake and I must refund it.'),
    ('Police / fine threat', 'They said they are police and I must pay a fine.'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final message = useTextEditingController(text: initialText);
    final sender = useTextEditingController();
    final error = useState<String?>(null);

    Future<void> paste() async {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final pasted = data?.text;
      if (pasted == null || pasted.isEmpty) return;
      message.text = pasted;
      error.value = null;
      HapticFeedback.lightImpact();
    }

    void addHint(String phrase) {
      final now = message.text.trim();
      if (now.contains(phrase)) return;
      message.text = now.isEmpty ? phrase : '$now $phrase';
      error.value = null;
      HapticFeedback.selectionClick();
    }

    void submit() {
      if (message.text.trim().length < 4) {
        error.value = l.emptyMessageError;
        return;
      }
      FocusScope.of(context).unfocus();
      ref.read(scanControllerProvider.notifier).check(message: message.text, sender: sender.text);
      context.push(Routes.result);
    }

    final callIntro = bn
        ? '\u0995\u09B2 \u09B6\u09C7\u09B7\u09C7 \u09B2\u09BF\u0996\u09C1\u09A8 \u0995\u09B2\u09BE\u09B0 \u0995\u09C0 \u0995\u09C0 \u09AC\u09B2\u09C7\u099B\u09C7, \u09AC\u09BE \u09A8\u09BF\u099A\u09C7\u09B0 \u09AC\u09CB\u09A4\u09BE\u09AE\u0997\u09C1\u09B2\u09CB \u099A\u09BE\u09AA\u09C1\u09A8\u0964 \u0986\u09AE\u09B0\u09BE \u09AC\u09B2\u09AC \u098F\u099F\u09BE \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE \u0995\u09BF \u09A8\u09BE\u0964'
        : 'After the call, write what the caller said, or tap the buttons below. We tell you if it looks like a scam.';

    return AppPage(
      title: forCall ? (bn ? '\u0995\u09B2 \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8' : 'Check a call') : l.checkMessage,
      speakText: forCall ? callIntro : l.scanInstructions,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (forCall) ...[
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AppColors.neelSoft, borderRadius: BorderRadius.circular(20)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.phone_in_talk_rounded, color: AppColors.neel, size: 32),
                  const SizedBox(width: 12),
                  Expanded(child: Text(callIntro, style: text.bodyLarge)),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(bn ? '\u0995\u09B2\u09BE\u09B0 \u0995\u09C0 \u09AC\u09B2\u09C7\u099B\u09C7?' : 'What did the caller say?', style: text.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (label, phrase) in bn ? _callHintsBn : _callHintsEn)
                  ActionChip(
                    avatar: Icon(Icons.add_rounded, size: 20, color: AppColors.neel),
                    label: Text(label, style: text.bodyMedium),
                    onPressed: () => addHint(phrase),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ] else
            Text(l.messageLabel, style: text.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: message,
            minLines: 5,
            maxLines: 10,
            style: text.bodyLarge,
            onChanged: (_) => error.value = null,
            decoration: InputDecoration(
              hintText: forCall
                  ? (bn ? '\u09AF\u09C7\u09AE\u09A8: \u09AC\u09BF\u0995\u09BE\u09B6 \u09A5\u09C7\u0995\u09C7 \u09AC\u09B2\u099B\u09C7, \u0985\u09CD\u09AF\u09BE\u0995\u09BE\u0989\u09A8\u09CD\u099F \u09AC\u09A8\u09CD\u09A7 \u09B9\u09AC\u09C7, \u0995\u09CB\u09A1\u099F\u09BE \u09A6\u09BF\u09A4\u09C7 \u09AC\u09B2\u099B\u09C7...' : 'e.g. said he is from bKash, my account will be blocked, asked for the code...')
                  : l.messageHint,
              errorText: error.value,
            ),
          ),
          if (!forCall) ...[
            const SizedBox(height: 12),
            BigButton(label: l.pasteButton, icon: Icons.content_paste_rounded, outlined: true, onPressed: paste),
          ],
          const SizedBox(height: 28),
          Text(forCall ? (bn ? '\u0995\u09CB\u09A8 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A5\u09C7\u0995\u09C7 \u0995\u09B2 \u098F\u09B8\u09C7\u099B\u09BF\u09B2? (\u0990\u099A\u09CD\u099B\u09BF\u0995)' : 'Which number called? (optional)') : l.senderLabel,
              style: text.titleMedium),
          const SizedBox(height: 8),
          TextField(
            controller: sender,
            style: text.bodyLarge,
            keyboardType: forCall ? TextInputType.phone : TextInputType.text,
            decoration: InputDecoration(hintText: forCall ? '01XXXXXXXXX' : l.senderHint),
          ),
          const SizedBox(height: 6),
          Text(
            forCall
                ? (bn
                    ? '\u09A8\u09AE\u09CD\u09AC\u09B0 \u09A6\u09BF\u09B2\u09C7 \u09A6\u09C7\u0996\u09BE\u09AC \u0985\u09A8\u09CD\u09AF\u09B0\u09BE \u098F\u099F\u09BF \u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u0995\u09B0\u09C7\u099B\u09C7\u09A8 \u0995\u09BF \u09A8\u09BE, \u0986\u09B0 \u09AC\u09CD\u09AF\u0995\u09CD\u09A4\u09BF\u0997\u09A4 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A5\u09C7\u0995\u09C7 "\u0985\u09AB\u09BF\u09B8\u09BF\u09AF\u09BC\u09BE\u09B2" \u0995\u09B2 \u09A7\u09B0\u09A4\u09C7 \u09AA\u09BE\u09B0\u09AC\u0964'
                    : 'With the number we can show if others reported it, and catch "official" calls from personal numbers.')
                : l.senderWhy,
            style: text.bodySmall,
          ),
          const SizedBox(height: 32),
          BigButton(label: l.checkNow, icon: Icons.shield_rounded, onPressed: submit),
        ],
      ),
    );
  }
}