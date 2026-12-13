import 'package:flutter/material.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/motion.dart';
import 'package:scamshield/features/scan/domain/entities/scan_result.dart';

/// Safe / careful / danger bar with a marker that slides to the result.
class RiskMeter extends StatelessWidget {
  const RiskMeter({super.key, required this.risk, required this.score});

  final RiskLevel risk;
  final double score;

  double get _position => switch (risk) {
        RiskLevel.none => 0.1,
        RiskLevel.low => 0.2,
        RiskLevel.medium => 0.5,
        RiskLevel.high => (0.72 + 0.28 * score).clamp(0.72, 1.0),
      };

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final bn = Localizations.localeOf(context).languageCode == 'bn';
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: 40,
              child: Stack(
                children: [
                  Positioned.fill(
                    top: 13,
                    bottom: 13,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Row(
                        // A ColoredBox with no child collapses to zero height unless stretched.
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: ColoredBox(color: AppColors.safe)),
                          Expanded(child: ColoredBox(color: AppColors.caution)),
                          Expanded(child: ColoredBox(color: AppColors.danger)),
                        ],
                      ),
                    ),
                  ),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: _position),
                    duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => Positioned(
                      left: value * (width - 36),
                      top: 2,
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.paper,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.ink, width: 4),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: _LevelChip(
                  label: l.meterSafe,
                  hint: bn ? 'সবুজ: বড় কোনো বিপদের লক্ষণ পাওয়া যায়নি' : 'Green: no strong warning signs found',
                  color: AppColors.safe,
                  active: risk == RiskLevel.none || risk == RiskLevel.low,
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: _LevelChip(
                  label: l.meterCaution,
                  hint: bn ? 'হলুদ: বিশ্বাস করার আগে যাচাই করুন' : 'Amber: verify before you trust it',
                  color: AppColors.caution,
                  active: risk == RiskLevel.medium,
                ),
              ),
            ),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: _LevelChip(
                  label: l.meterDanger,
                  hint: bn ? 'লাল: সম্ভবত প্রতারণা, উত্তর দেবেন না' : 'Red: likely a scam, do not reply',
                  color: AppColors.danger,
                  active: risk == RiskLevel.high,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A meter label that reacts to mouse hover (web, desktop) and finger press
/// (phone). Tapping it shows what the level means.
class _LevelChip extends StatefulWidget {
  const _LevelChip({required this.label, required this.hint, required this.color, required this.active});

  final String label;
  final String hint;
  final Color color;
  final bool active;

  @override
  State<_LevelChip> createState() => _LevelChipState();
}

class _LevelChipState extends State<_LevelChip> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final lifted = _hovered || _pressed;
    return Tooltip(
      message: widget.hint,
      triggerMode: TooltipTriggerMode.tap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Listener(
          onPointerDown: (_) => setState(() => _pressed = true),
          onPointerUp: (_) => setState(() => _pressed = false),
          onPointerCancel: (_) => setState(() => _pressed = false),
          child: AnimatedScale(
            scale: lifted ? 1.08 : 1,
            duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 120),
            child: AnimatedContainer(
              duration: context.reduceMotion ? Duration.zero : const Duration(milliseconds: 120),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: widget.active || lifted ? 0.24 : 0.07),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: widget.color, width: widget.active ? 2.5 : 1),
              ),
              child: Text(
                widget.label,
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: AppColors.ink, fontWeight: widget.active ? FontWeight.w700 : null),
              ),
            ),
          ),
        ),
      ),
    );
  }
}