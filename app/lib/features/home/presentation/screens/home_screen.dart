import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/router/routes.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/big_tile.dart';
import 'package:scamshield/core/widgets/language_toggle.dart';
import 'package:scamshield/core/widgets/shield_mark.dart';
import 'package:scamshield/core/widgets/speak_button.dart';
import 'package:scamshield/features/alerts/scam_alert.dart';
import 'package:scamshield/features/home/presentation/widgets/check_hero_card.dart';

class HomeScreen extends HookConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final bn = ref.watch(settingsControllerProvider).languageCode == 'bn';

    // Today's scam alert pops up once a day, after Home has appeared.
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) showScamAlert(context, ref, bn: bn);
      });
      return null;
    }, const []);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          children: [
            Row(
              children: [
                Semantics(label: l.appTitle, child: const ShieldMark()),
                const Spacer(),
                const LanguageToggle(),
                const SizedBox(width: 8),
                SpeakButton(text: l.homeGreeting),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  iconSize: 30,
                  tooltip: l.settings,
                  style: IconButton.styleFrom(minimumSize: const Size(56, 56)),
                  onPressed: () => context.push(Routes.settings),
                  icon: const Icon(Icons.settings_rounded),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(l.appTitle, style: text.titleLarge?.copyWith(color: AppColors.neel)),
            const SizedBox(height: 4),
            Text(l.homeGreeting, style: text.headlineMedium),
            const SizedBox(height: 24),
            CheckHeroCard(onTap: () => context.push(Routes.scan)),
            const SizedBox(height: 16),
            BigTile(
              icon: Icons.phone_in_talk_rounded,
              title: bn ? '\u0995\u09B2 \u09AF\u09BE\u099A\u09BE\u0987 \u0995\u09B0\u09C1\u09A8' : 'Check a call',
              onTap: () => context.push(Routes.checkCall),
            ),
            const SizedBox(height: 12),
            BigTile(
              icon: Icons.campaign_rounded,
              title: bn ? '\u0986\u099C\u0995\u09C7\u09B0 \u09B8\u09A4\u09B0\u09CD\u0995\u09AC\u09BE\u09B0\u09CD\u09A4\u09BE' : "Today's scam alert",
              onTap: () => showScamAlert(context, ref, bn: bn, force: true),
            ),
            const SizedBox(height: 12),
            BigTile(
              icon: Icons.payments_rounded,
              title: bn ? '\u099F\u09BE\u0995\u09BE \u09AA\u09BE\u09A0\u09BE\u09A8\u09CB\u09B0 \u0986\u0997\u09C7 \u099A\u09C7\u0995' : 'Before you pay',
              onTap: () => context.push(Routes.payCheck),
            ),
            const SizedBox(height: 12),
            BigTile(
              icon: Icons.school_rounded,
              title: l.practice,
              onTap: () => context.push(Routes.simulator),
            ),
            const SizedBox(height: 12),
            BigTile(
              icon: Icons.family_restroom_rounded,
              title: l.familyGuard,
              tone: TileTone.safe,
              onTap: () => context.push(Routes.family),
            ),
            const SizedBox(height: 12),
            BigTile(
              icon: Icons.sos_rounded,
              title: l.scammed,
              tone: TileTone.danger,
              onTap: () => context.push(Routes.emergency),
            ),
          ],
        ),
      ),
    );
  }
}