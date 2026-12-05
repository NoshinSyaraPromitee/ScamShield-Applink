import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:scamshield/core/settings/settings_controller.dart';
import 'package:scamshield/core/theme/app_colors.dart';

/// Compact Bangla / English switch, shown in every page header.
class LanguageToggle extends ConsumerWidget {
  const LanguageToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final code = ref.watch(settingsControllerProvider).languageCode;
    final notifier = ref.read(settingsControllerProvider.notifier);
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(fontSize: 16);

    Widget side(String label, String value, String semantics) {
      final on = code == value;
      return Semantics(
        button: true,
        selected: on,
        label: semantics,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: on
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  notifier.setLanguage(value);
                },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            constraints: const BoxConstraints(minWidth: 48, minHeight: 44),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: on ? AppColors.neel : Colors.transparent,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(label, style: style?.copyWith(color: on ? Colors.white : AppColors.neel)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.neel, width: 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          side('\u09AC\u09BE\u0982', 'bn', '\u09AC\u09BE\u0982\u09B2\u09BE'),
          side('EN', 'en', 'English'),
        ],
      ),
    );
  }
}