import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/di/injection.dart';
import 'package:scamshield/core/router/routes.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/storage/pref_keys.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_button.dart';
import 'package:scamshield/core/widgets/language_toggle.dart';
import 'package:scamshield/core/widgets/shield_mark.dart';
import 'package:scamshield/core/widgets/speak_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// First-launch guide: what ScamShield is and what it does, in 5 short pages.
/// Shown once (PrefKeys.seenWelcome); reopen it from Settings.
class WelcomeScreen extends HookConsumerWidget {
  const WelcomeScreen({super.key});

  static const _pages = <_Page>[
    _Page(
      icon: Icons.verified_user_rounded,
      titleBn: 'ScamShield BD-\u09A4\u09C7 \u09B8\u09CD\u09AC\u09BE\u0997\u09A4\u09AE',
      titleEn: 'Welcome to ScamShield BD',
      bodyBn: '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE\u09B0 \u09AE\u09C7\u09B8\u09C7\u099C, \u0995\u09B2 \u0986\u09B0 \u099F\u09BE\u0995\u09BE\u09B0 \u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09A3\u09BE \u09A5\u09C7\u0995\u09C7 \u09AC\u09BE\u0982\u09B2\u09BE\u09AF\u09BC \u09B8\u09C1\u09B0\u0995\u09CD\u09B7\u09BE\u0964 \u09AF\u09C7\u0995\u09CB\u09A8\u09CB \u09AB\u09CB\u09A8\u09C7 \u0995\u09BE\u099C \u0995\u09B0\u09C7\u0964',
      bodyEn: 'Bangla-first protection from scam messages, calls and payment fraud. Works on any phone.',
    ),
    _Page(
      icon: Icons.fact_check_rounded,
      titleBn: '\u09AF\u09C7\u0995\u09CB\u09A8\u09CB \u09AE\u09C7\u09B8\u09C7\u099C \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8',
      titleEn: 'Check any message',
      bodyBn: '\u09B8\u09A8\u09CD\u09A6\u09C7\u09B9\u099C\u09A8\u0995 SMS \u09AA\u09C7\u09B2\u09C7 \u09AC\u09BE\u0982\u09B2\u09BE\u09B2\u09BF\u0982\u0995 \u09A8\u09AE\u09CD\u09AC\u09B0 \u09A5\u09C7\u0995\u09C7 21213-\u098F \u09B2\u09BF\u0996\u09C1\u09A8: scam <\u09AE\u09C7\u09B8\u09C7\u099C>\u0964 \u0985\u09A5\u09AC\u09BE \u0985\u09CD\u09AF\u09BE\u09AA\u09C7 \u09AA\u09C7\u09B8\u09CD\u099F \u0995\u09B0\u09C1\u09A8\u0964 \u0986\u09AE\u09B0\u09BE \u099C\u09BE\u09A8\u09BE\u09AC \u099D\u09C1\u0981\u0995\u09BF \u0995\u09A4\u099F\u09BE, \u0986\u09B0 \u0995\u09C7\u09A8\u0964',
      bodyEn: 'Got a suspicious SMS? From a Banglalink number, send scam <message> to 21213, or paste it here. We tell you the risk, and why.',
    ),
    _Page(
      icon: Icons.payments_rounded,
      titleBn: '\u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB\u09B0 \u0986\u0997\u09C7',
      titleEn: 'Before you pay',
      bodyBn: '\u09AC\u09BF\u0995\u09BE\u09B6 \u09AC\u09BE \u09A8\u0997\u09A6\u09C7 \u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB\u09B0 \u0986\u0997\u09C7 \u09A8\u09AE\u09CD\u09AC\u09B0\u099F\u09BE \u099A\u09C7\u0995 \u0995\u09B0\u09C1\u09A8\u0964 \u09EB\u099F\u09BF \u09B8\u09B9\u099C \u09AA\u09CD\u09B0\u09B6\u09CD\u09A8\u09C7\u09B0 \u0989\u09A4\u09CD\u09A4\u09B0 \u09A6\u09BF\u09B2\u09C7\u0987 \u09B8\u09A4\u09B0\u09CD\u0995\u09AC\u09BE\u09B0\u09CD\u09A4\u09BE \u09AA\u09BE\u09AC\u09C7\u09A8\u0964',
      bodyEn: 'Check a number before you send money on bKash or Nagad. Answer 5 simple questions and get a warning.',
    ),
    _Page(
      icon: Icons.sos_rounded,
      titleBn: '\u09AA\u09CD\u09B0\u09A4\u09BE\u09B0\u09BF\u09A4 \u09B9\u09B2\u09C7',
      titleEn: "If you've been scammed",
      bodyBn: '\u09A7\u09BE\u09AA\u09C7 \u09A7\u09BE\u09AA\u09C7 \u0995\u09C0 \u0995\u09B0\u09AC\u09C7\u09A8 \u09A4\u09BE \u09A6\u09C7\u0996\u09C1\u09A8, \u0986\u09B0 \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09BE \u09B9\u09C7\u09B2\u09CD\u09AA\u09B2\u09BE\u0987\u09A8\u09C7 \u098F\u0995 \u099A\u09BE\u09AA\u09C7 \u0995\u09B2 \u0995\u09B0\u09C1\u09A8\u0964',
      bodyEn: 'See what to do step by step, and call verified helplines with one tap.',
    ),
    _Page(
      icon: Icons.family_restroom_rounded,
      titleBn: '\u09AB\u09CD\u09AF\u09BE\u09AE\u09BF\u09B2\u09BF \u0997\u09BE\u09B0\u09CD\u09A1',
      titleEn: 'Family Guard',
      bodyBn: '\u09AC\u09BE\u09AC\u09BE-\u09AE\u09BE \u099D\u09C1\u0981\u0995\u09BF\u09AA\u09C2\u09B0\u09CD\u09A3 \u09AE\u09C7\u09B8\u09C7\u099C \u09AA\u09C7\u09B2\u09C7 \u0986\u09AA\u09A8\u09BF \u09B8\u09A4\u09B0\u09CD\u0995\u09AC\u09BE\u09B0\u09CD\u09A4\u09BE \u09AA\u09BE\u09AC\u09C7\u09A8\u0964 \u09AE\u09C7\u09B8\u09C7\u099C\u09C7\u09B0 \u09B2\u09C7\u0996\u09BE \u0995\u0996\u09A8\u09CB \u09B6\u09C7\u09AF\u09BC\u09BE\u09B0 \u09B9\u09AF\u09BC \u09A8\u09BE\u0964',
      bodyEn: 'Get an alert when your parent receives a high-risk message. The message text is never shared.',
    ),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';
    final controller = usePageController();
    final index = useState(0);
    final last = index.value == _pages.length - 1;
    final page = _pages[index.value];

    Future<void> finish() async {
      await getIt<SharedPreferences>().setBool(PrefKeys.seenWelcome, true);
      if (context.mounted) context.go(Routes.home);
    }

    void next() => controller.nextPage(
          duration: MediaQuery.disableAnimationsOf(context) ? const Duration(milliseconds: 1) : const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            children: [
              Row(
                children: [
                  const ShieldMark(),
                  const Spacer(),
                  const LanguageToggle(),
                  const SizedBox(width: 8),
                  SpeakButton(text: '${bn ? page.titleBn : page.titleEn}. ${bn ? page.bodyBn : page.bodyEn}'),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: controller,
                  itemCount: _pages.length,
                  onPageChanged: (i) => index.value = i,
                  itemBuilder: (context, i) {
                    final p = _pages[i];
                    return Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 140,
                              height: 140,
                              decoration: BoxDecoration(color: AppColors.neelSoft, shape: BoxShape.circle),
                              child: Icon(p.icon, size: 76, color: AppColors.neel),
                            ),
                            const SizedBox(height: 32),
                            Text(
                              bn ? p.titleBn : p.titleEn,
                              textAlign: TextAlign.center,
                              style: text.headlineMedium,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              bn ? p.bodyBn : p.bodyEn,
                              textAlign: TextAlign.center,
                              style: text.bodyLarge?.copyWith(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Semantics(
                label: '${index.value + 1} / ${_pages.length}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        margin: const EdgeInsets.symmetric(horizontal: 5),
                        width: i == index.value ? 28 : 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == index.value ? AppColors.neel : AppColors.line,
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              BigButton(
                label: last ? (bn ? '\u09B6\u09C1\u09B0\u09C1 \u0995\u09B0\u09C1\u09A8' : 'Get started') : (bn ? '\u09AA\u09B0\u09AC\u09B0\u09CD\u09A4\u09C0' : 'Next'),
                icon: last ? Icons.check_rounded : Icons.arrow_forward_rounded,
                onPressed: last ? finish : next,
              ),
              if (!last) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: finish,
                  child: Text(bn ? '\u09AC\u09BE\u09A6 \u09A6\u09BF\u09A8' : 'Skip', style: text.titleMedium?.copyWith(color: AppColors.muted)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Page {
  const _Page({
    required this.icon,
    required this.titleBn,
    required this.titleEn,
    required this.bodyBn,
    required this.bodyEn,
  });

  final IconData icon;
  final String titleBn;
  final String titleEn;
  final String bodyBn;
  final String bodyEn;
}