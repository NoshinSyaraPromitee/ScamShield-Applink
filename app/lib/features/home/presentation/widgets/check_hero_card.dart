import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:scamshield/core/l10n/l10n.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:scamshield/core/widgets/motion.dart';
import 'package:scamshield/core/widgets/stitched.dart';

/// The main action. Classic look: stitched like a kantha quilt.
/// Bright look: a burnt-orange card with a low sun rising in the corner.
class CheckHeroCard extends StatelessWidget {
  const CheckHeroCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    final bright = AppColors.isBright;
    final radius = BorderRadius.circular(28);

    Widget icon = Container(
      width: 76,
      height: 76,
      decoration: BoxDecoration(color: AppColors.paper, shape: BoxShape.circle),
      child: Icon(Icons.mark_email_unread_rounded, size: 42, color: AppColors.neel),
    );
    if (!context.reduceMotion) {
      icon = icon
          .animate()
          .scale(begin: const Offset(0.6, 0.6), end: const Offset(1, 1), duration: 800.ms, curve: Curves.elasticOut);
    }

    final body = Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          icon,
          const SizedBox(height: 16),
          Text(l.checkMessage, style: text.displaySmall?.copyWith(color: Colors.white)),
          const SizedBox(height: 6),
          Text(l.checkMessageHint, style: text.bodyLarge?.copyWith(color: AppColors.heroHint)),
          const SizedBox(height: 20),
          Container(
            height: bright ? 56 : 60,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(18)),
            child: Text(l.startCheck, style: text.labelLarge?.copyWith(color: AppColors.neel)),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      label: '${l.checkMessage}. ${l.checkMessageHint}',
      excludeSemantics: true,
      child: Material(
        color: AppColors.neel,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: radius,
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: bright
              ? CustomPaint(painter: const _SunPainter(), child: body)
              : Stitched(radius: 28, child: body),
        ),
      ),
    );
  }
}

/// Concentric rings of soft white in the top-right corner, like a sun at dawn.
/// Kept faint so white text stays readable on top of it.
class _SunPainter extends CustomPainter {
  const _SunPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width, 0);
    final outer = size.width * 0.62;
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.07);
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(center, outer * (1 - i * 0.24), paint);
    }
  }

  @override
  bool shouldRepaint(_SunPainter oldDelegate) => false;
}