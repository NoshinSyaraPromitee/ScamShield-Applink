import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:intl/intl.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens Google Maps searching for police stations around the user.
Future<void> openNearestPolice() => launchUrl(
      Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent('police station')}'),
      mode: LaunchMode.externalApplication,
    );

/// Lets a family member know by a normal SMS from the user's own SIM.
///
/// Shows a short dialog with the saved family number (the same number the
/// "Notify family" box below uses), so the user can see or change who gets it.
/// Then the messages app opens with a short, calm message ready; the user
/// presses Send there. If no messages app can open, the text is copied instead.
Future<void> tellFamilyBySms(BuildContext context, bool bn) async {
  final prefs = getIt<SharedPreferences>();
  final controller = TextEditingController(text: prefs.getString(PrefKeys.familyNumber) ?? '');
  final number = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(bn ? 'পরিবারকে জানান' : 'Tell your family'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(bn
              ? 'মেসেজ অ্যাপে ছোট একটি মেসেজ লেখা থাকবে। সেখানে Send চাপুন।'
              : 'Your messages app opens with a short message ready. Press Send there.'),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            keyboardType: TextInputType.phone,
            autofocus: controller.text.isEmpty,
            decoration: InputDecoration(
              labelText: bn ? 'পরিবারের কারো নম্বর' : "Family member's number",
              prefixIcon: const Icon(Icons.family_restroom_rounded),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(bn ? 'বাতিল' : 'Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.replaceAll(RegExp(r'[^0-9+]'), '')),
          child: Text(bn ? 'মেসেজ খুলুন' : 'Open messages'),
        ),
      ],
    ),
  );
  if (number == null || !context.mounted) return; // Cancel
  if (number.replaceAll('+', '').length < 11) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(bn ? 'পুরো ফোন নম্বর লিখুন।' : 'Please enter a full phone number.')),
    );
    return;
  }
  await prefs.setString(PrefKeys.familyNumber, number);
  final msg = bn
      ? 'আমি সম্ভবত প্রতারণার শিকার হয়েছি। সময় পেলে আমাকে একটু কল করো। - ScamShield BD'
      : 'I may have been scammed. Please call me when you can. - ScamShield BD';
  final ok = await launchUrl(Uri.parse('sms:$number?body=${Uri.encodeComponent(msg)}'));
  if (!ok && context.mounted) {
    await Clipboard.setData(ClipboardData(text: msg));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(bn
            ? 'মেসেজ অ্যাপ খোলা যায়নি। মেসেজটি কপি হয়েছে, নিজে পাঠিয়ে দিন।'
            : "Couldn't open messages. The text is copied: send it yourself."),
      ),
    );
  }
}

/// Always-visible row: tell a family member by SMS, the nearest police
/// station, and a small "call 999" line for when someone is in danger right
/// now. Most scams are not a 999 emergency, so 999 is not the main button.
class SosBar extends StatelessWidget {
  const SosBar({super.key, required this.bn});

  final bool bn;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.neel, minimumSize: const Size.fromHeight(60)),
                onPressed: () => tellFamilyBySms(context, bn),
                icon: const Icon(Icons.family_restroom_rounded, size: 28),
                label: Text(bn ? 'পরিবারকে জানান' : 'Tell my family', style: style?.copyWith(color: Colors.white)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(60)),
                onPressed: openNearestPolice,
                icon: const Icon(Icons.local_police_rounded, size: 28),
                label: Text(bn ? '\u0995\u09BE\u099B\u09C7\u09B0 \u09A5\u09BE\u09A8\u09BE' : 'Nearest police', style: style?.copyWith(color: AppColors.neel)),
              ),
            ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            onPressed: () => launchUrl(Uri(scheme: 'tel', path: '999')),
            icon: const Icon(Icons.call_rounded),
            label: Text(bn ? 'এখনই বিপদে আছেন? ৯৯৯-এ কল করুন' : 'In danger right now? Call 999'),
          ),
        ),
      ],
    );
  }
}

/// The steps for this situation as a checklist. Ticks are saved on the phone,
/// so the user can come back later and see what is still left to do.
class RecoveryChecklist extends HookWidget {
  const RecoveryChecklist({
    super.key,
    required this.nodeId,
    required this.steps,
    required this.bn,
    required this.languageCode,
    required this.onChanged,
  });

  final String nodeId;
  final List<String> steps;
  final bool bn;
  final String languageCode;
  final ValueChanged<Set<int>> onChanged;

  static String _key(String nodeId) => '${PrefKeys.recoveryChecked}.$nodeId';

  static Set<int> load(String nodeId) =>
      (getIt<SharedPreferences>().getStringList(_key(nodeId)) ?? const []).map(int.tryParse).whereType<int>().toSet();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final done = useState<Set<int>>(load(nodeId));

    Future<void> toggle(int i) async {
      HapticFeedback.selectionClick();
      final next = {...done.value};
      next.contains(i) ? next.remove(i) : next.add(i);
      done.value = next;
      onChanged(next);
      await getIt<SharedPreferences>().setStringList(_key(nodeId), next.map((e) => '$e').toList());
    }

    final count = done.value.where((i) => i < steps.length).length;
    final progress = steps.isEmpty ? 0.0 : count / steps.length;
    final counter = localDigits('$count / ${steps.length}', languageCode);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(bn ? '\u09AF\u09BE \u0995\u09B0\u09A4\u09C7 \u09B9\u09AC\u09C7' : 'What to do now', style: text.headlineMedium)),
            Text(bn ? '$counter \u09B8\u09AE\u09CD\u09AA\u09A8\u09CD\u09A8' : '$counter done', style: text.titleMedium?.copyWith(color: AppColors.neel)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 10,
            backgroundColor: AppColors.line,
            color: count == steps.length ? AppColors.safe : AppColors.neel,
          ),
        ),
        const SizedBox(height: 16),
        for (final (i, step) in steps.indexed)
          _CheckTile(
            number: localDigits('${i + 1}', languageCode),
            text: step,
            checked: done.value.contains(i),
            onTap: () => toggle(i),
          ),
      ],
    );
  }
}

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.number, required this.text, required this.checked, required this.onTap});

  final String number;
  final String text;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(20);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        checked: checked,
        label: text,
        excludeSemantics: true,
        child: Material(
          color: checked ? AppColors.safeSoft : AppColors.paper,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: checked ? AppColors.safe : AppColors.line, width: 2),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: checked ? AppColors.safe : AppColors.neel,
                      shape: BoxShape.circle,
                    ),
                    child: checked
                        ? const Icon(Icons.check_rounded, color: Colors.white, size: 26)
                        : Text(number, style: style.titleMedium?.copyWith(color: Colors.white)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      text,
                      style: style.bodyLarge?.copyWith(
                        color: checked ? AppColors.muted : AppColors.ink,
                        decoration: checked ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fill in a few details, then copy a ready-made report (for the bank, bKash,
/// a GD at the police station) or send a short SMS to a family member.
class IncidentReportCard extends HookWidget {
  const IncidentReportCard({
    super.key,
    required this.bn,
    required this.whatHappened,
    required this.steps,
    required this.checked,
  });

  final bool bn;
  final String whatHappened;
  final List<String> steps;
  final Set<int> checked;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final prefs = getIt<SharedPreferences>();
    final when = useMemoized(() => DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()));
    final scammer = useTextEditingController();
    final amount = useTextEditingController();
    final txn = useTextEditingController();
    final details = useTextEditingController();
    final family = useTextEditingController(text: prefs.getString(PrefKeys.familyNumber) ?? '');

    String report() {
      String line(String bnLabel, String enLabel, String value) =>
          '${bn ? bnLabel : enLabel}: ${value.trim().isEmpty ? '-' : value.trim()}';
      final done = [
        for (final (i, s) in steps.indexed) '${checked.contains(i) ? '[x]' : '[ ]'} $s',
      ];
      return [
        bn ? '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE\u09B0 \u0998\u099F\u09A8\u09BE\u09B0 \u09AC\u09BF\u09AC\u09B0\u09A3 (ScamShield BD)' : 'Scam incident report (ScamShield BD)',
        line('\u09B0\u09BF\u09AA\u09CB\u09B0\u09CD\u099F \u09B2\u09C7\u0996\u09BE\u09B0 \u09B8\u09AE\u09AF\u09BC', 'Report written', when),
        line('\u0995\u09C0 \u09B9\u09AF\u09BC\u09C7\u099B\u09C7', 'What happened', whatHappened),
        line('\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u0995\u09C7\u09B0 \u09A8\u09AE\u09CD\u09AC\u09B0', "Scammer's number", scammer.text),
        line('\u099F\u09BE\u0995\u09BE\u09B0 \u09AA\u09B0\u09BF\u09AE\u09BE\u09A3', 'Amount (Tk)', amount.text),
        line('\u099F\u09CD\u09B0\u09BE\u09A8\u099C\u09CD\u09AF\u09BE\u0995\u09B6\u09A8 \u0986\u0987\u09A1\u09BF', 'Transaction ID', txn.text),
        line('\u09AC\u09BF\u09B8\u09CD\u09A4\u09BE\u09B0\u09BF\u09A4', 'Details', details.text),
        '',
        bn ? '\u09AF\u09BE \u0995\u09B0\u09BE \u09B9\u09AF\u09BC\u09C7\u099B\u09C7:' : 'Steps taken:',
        ...done,
      ].join('\n');
    }

    Future<void> copy() async {
      await Clipboard.setData(ClipboardData(text: report()));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(bn
              ? '\u09AC\u09BF\u09AC\u09B0\u09A3 \u0995\u09AA\u09BF \u09B9\u09AF\u09BC\u09C7\u099B\u09C7\u0964 \u09AC\u09CD\u09AF\u09BE\u0982\u0995, \u09AC\u09BF\u0995\u09BE\u09B6 \u09AC\u09BE \u09A5\u09BE\u09A8\u09BE\u09AF\u09BC \u09AA\u09C7\u09B8\u09CD\u099F \u0995\u09B0\u09C7 \u09A6\u09BF\u09A8\u0964'
              : 'Report copied. Paste it for the bank, bKash or the police.'),
        ),
      );
    }

    Future<void> notifyFamily() async {
      final number = family.text.replaceAll(RegExp(r'[^0-9+]'), '');
      await prefs.setString(PrefKeys.familyNumber, number);
      final msg = bn
          ? '\u0986\u09AE\u09BF \u09B8\u09AE\u09CD\u09AD\u09AC\u09A4 \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE\u09B0 \u09B6\u09BF\u0995\u09BE\u09B0 \u09B9\u09AF\u09BC\u09C7\u099B\u09BF ($whatHappened)\u0964 \u09A6\u09AF\u09BC\u09BE \u0995\u09B0\u09C7 \u098F\u0996\u09A8\u0987 \u0986\u09AE\u09BE\u0995\u09C7 \u0995\u09B2 \u0995\u09B0\u09CB\u0964 - ScamShield BD'
          : 'I may have been scammed ($whatHappened). Please call me now. - ScamShield BD';
      final ok = await launchUrl(Uri.parse('sms:$number?body=${Uri.encodeComponent(msg)}'));
      if (!ok && context.mounted) {
        await Clipboard.setData(ClipboardData(text: msg));
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(bn
                ? '\u09AE\u09C7\u09B8\u09C7\u099C \u0985\u09CD\u09AF\u09BE\u09AA \u0996\u09CB\u09B2\u09BE \u09AF\u09BE\u09AF\u09BC\u09A8\u09BF\u0964 \u09AE\u09C7\u09B8\u09C7\u099C\u099F\u09BF \u0995\u09AA\u09BF \u09B9\u09AF\u09BC\u09C7\u099B\u09C7, \u09A8\u09BF\u099C\u09C7 \u09AA\u09BE\u09A0\u09BF\u09AF\u09BC\u09C7 \u09A6\u09BF\u09A8\u0964'
                : "Couldn't open messages. The text is copied: send it yourself."),
          ),
        );
      }
    }

    InputDecoration deco(String label, IconData icon, {String? hint}) =>
        InputDecoration(labelText: label, hintText: hint, prefixIcon: Icon(icon));

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.line, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.description_rounded, color: AppColors.neel, size: 32),
              const SizedBox(width: 10),
              Expanded(child: Text(bn ? '\u0998\u099F\u09A8\u09BE\u09B0 \u09AC\u09BF\u09AC\u09B0\u09A3' : 'Incident report', style: text.titleLarge)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            bn
                ? '\u09AF\u09A4\u099F\u09C1\u0995\u09C1 \u099C\u09BE\u09A8\u09C7\u09A8 \u09B2\u09BF\u0996\u09C1\u09A8\u0964 \u09AC\u09CD\u09AF\u09BE\u0982\u0995, \u09AC\u09BF\u0995\u09BE\u09B6/\u09A8\u0997\u09A6 \u09AC\u09BE \u09A5\u09BE\u09A8\u09BE\u09AF\u09BC \u099C\u09BF\u09A1\u09BF \u0995\u09B0\u09BE\u09B0 \u09B8\u09AE\u09AF\u09BC \u0995\u09BE\u099C\u09C7 \u09B2\u09BE\u0997\u09AC\u09C7\u0964 \u0995\u09CB\u09A8\u09CB \u09AA\u09BF\u09A8 \u09AC\u09BE \u09AA\u09BE\u09B8\u0993\u09AF\u09BC\u09BE\u09B0\u09CD\u09A1 \u09B2\u09BF\u0996\u09AC\u09C7\u09A8 \u09A8\u09BE\u0964'
                : 'Fill in what you know. It helps with the bank, bKash/Nagad or a GD at the police station. Never write a PIN or password.',
            style: text.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: scammer,
            keyboardType: TextInputType.phone,
            decoration: deco(bn ? '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u0995\u09C7\u09B0 \u09A8\u09AE\u09CD\u09AC\u09B0' : "Scammer's number", Icons.phone_rounded, hint: '01XXXXXXXXX'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            keyboardType: TextInputType.number,
            decoration: deco(bn ? '\u099F\u09BE\u0995\u09BE\u09B0 \u09AA\u09B0\u09BF\u09AE\u09BE\u09A3' : 'Amount (Tk)', Icons.payments_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: txn,
            decoration: deco(bn ? '\u099F\u09CD\u09B0\u09BE\u09A8\u099C\u09CD\u09AF\u09BE\u0995\u09B6\u09A8 \u0986\u0987\u09A1\u09BF' : 'Transaction ID', Icons.receipt_long_rounded),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: details,
            minLines: 2,
            maxLines: 4,
            decoration: deco(bn ? '\u0986\u09B0 \u0995\u09C0 \u09AE\u09A8\u09C7 \u0986\u099B\u09C7?' : 'Anything else you remember?', Icons.edit_note_rounded),
          ),
          const SizedBox(height: 16),
          BigButton(
            label: bn ? '\u09AC\u09BF\u09AC\u09B0\u09A3 \u0995\u09AA\u09BF \u0995\u09B0\u09C1\u09A8' : 'Copy incident report',
            icon: Icons.copy_rounded,
            onPressed: copy,
          ),
          const SizedBox(height: 24),
          Text(bn ? '\u09AA\u09B0\u09BF\u09AC\u09BE\u09B0\u0995\u09C7 \u099C\u09BE\u09A8\u09BE\u09A8' : 'Notify family', style: text.titleMedium),
          const SizedBox(height: 10),
          TextField(
            controller: family,
            keyboardType: TextInputType.phone,
            decoration: deco(
              bn ? '\u09AA\u09B0\u09BF\u09AC\u09BE\u09B0\u09C7\u09B0 \u0995\u09BE\u09B0\u09CB \u09A8\u09AE\u09CD\u09AC\u09B0' : "Family member's number",
              Icons.family_restroom_rounded,
              hint: '01XXXXXXXXX',
            ),
          ),
          const SizedBox(height: 12),
          BigButton(
            label: bn ? '\u09AA\u09B0\u09BF\u09AC\u09BE\u09B0\u0995\u09C7 \u09AE\u09C7\u09B8\u09C7\u099C \u09AA\u09BE\u09A0\u09BE\u09A8' : 'Send SMS to family',
            icon: Icons.sms_rounded,
            outlined: true,
            onPressed: notifyFamily,
          ),
        ],
      ),
    );
  }
}