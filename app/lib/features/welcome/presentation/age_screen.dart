import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/profile/profile_controller.dart';
import 'package:scamshield/core/router/app_router.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/core/widgets/language_toggle.dart';
import 'package:scamshield/core/widgets/shield_mark.dart';

/// First question on first launch. 60 and over keeps the calm indigo look with
/// large text; under 60 gets the orange look.
class AgeScreen extends HookConsumerWidget {
  const AgeScreen({super.key});

  static int? _parse(String raw) {
    // Accept Bangla digits too.
    final ascii = raw.trim().split('').map((c) {
      final u = c.codeUnitAt(0);
      return (u >= 0x09E6 && u <= 0x09EF) ? String.fromCharCode(u - 0x09E6 + 0x30) : c;
    }).join();
    return int.tryParse(ascii);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final saved = ref.watch(profileProvider);
    final controller = useTextEditingController(text: saved?.toString() ?? '');
    final error = useState(false);

    Future<void> save() async {
      final age = _parse(controller.text);
      if (age == null || age < 5 || age > 120) {
        error.value = true;
        return;
      }
      // Read everything before the first await: the look change rebuilds the app.
      final router = ref.read(routerProvider);
      final settings = ref.read(settingsControllerProvider.notifier);
      final profile = ref.read(profileProvider.notifier);
      await settings.setLargeText(age >= 60);
      await profile.setAge(age);
      router.go(Routes.home);
    }

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            const Row(children: [ShieldMark(), Spacer(), LanguageToggle()]),
            const SizedBox(height: 48),
            Text(bn ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u09AC\u09AF\u09BC\u09B8 \u0995\u09A4?' : 'How old are you?', style: text.displaySmall),
            const SizedBox(height: 8),
            Text(
              bn ? '\u0986\u09AA\u09A8\u09BE\u09B0 \u099C\u09A8\u09CD\u09AF \u0985\u09CD\u09AF\u09BE\u09AA\u099F\u09BF \u09B8\u09BE\u099C\u09BF\u09AF\u09BC\u09C7 \u09A6\u09C7\u09AC\u0964' : "We'll set up the app to suit you.",
              style: text.bodyLarge?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              maxLength: 3,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9\u09E6-\u09EF]'))],
              style: text.displaySmall,
              textAlign: TextAlign.center,
              onChanged: (_) => error.value = false,
              onSubmitted: (_) => save(),
              decoration: InputDecoration(
                counterText: '',
                labelText: bn ? '\u09AC\u09AF\u09BC\u09B8 (\u09AC\u099B\u09B0)' : 'Age (years)',
                errorText: error.value ? (bn ? '\u09EB \u09A5\u09C7\u0995\u09C7 \u09E7\u09E8\u09E6-\u098F\u09B0 \u09AE\u09A7\u09CD\u09AF\u09C7 \u09AC\u09AF\u09BC\u09B8 \u09B2\u09BF\u0996\u09C1\u09A8\u0964' : 'Enter an age between 5 and 120.') : null,
              ),
            ),
            const SizedBox(height: 24),
            BigButton(
              label: bn ? '\u099A\u09BE\u09B2\u09BF\u09AF\u09BC\u09C7 \u09AF\u09BE\u09A8' : 'Continue',
              icon: Icons.arrow_forward_rounded,
              onPressed: save,
            ),
            const SizedBox(height: 16),
            Text(
              bn
                  ? '\u09EC\u09E6 \u09AC\u09BE \u09A4\u09BE\u09B0 \u09AC\u09C7\u09B6\u09BF \u09B9\u09B2\u09C7 \u09AC\u09A1\u09BC \u09B2\u09C7\u0996\u09BE \u0986\u09B0 \u09B6\u09BE\u09A8\u09CD\u09A4 \u09B0\u0982 \u099A\u09BE\u09B2\u09C1 \u09B9\u09AC\u09C7\u0964 \u09AA\u09B0\u09C7 \u09B8\u09C7\u099F\u09BF\u0982\u09B8 \u09A5\u09C7\u0995\u09C7 \u09AC\u09A6\u09B2\u09BE\u09A4\u09C7 \u09AA\u09BE\u09B0\u09AC\u09C7\u09A8\u0964'
                  : '60 or over: larger text and calm colours. You can change this later in Settings.',
              style: text.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}