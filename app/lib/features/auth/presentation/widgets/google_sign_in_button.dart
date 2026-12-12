import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scamshield/core/theme/app_colors.dart';
import 'package:shimmer/shimmer.dart';

/// "Continue with Google" for Android, shaped like BigButton (68 px tall,
/// 20 px corners, 2 px border) so it sits naturally under "Log in".
///
/// Google's branding guidelines ask for the official "G" logo on custom
/// sign-in buttons. Download it from Google's Sign in with Google branding
/// guidelines page and save it as assets/images/google_g.png; until then a
/// neutral account icon is shown.
class GoogleSignInButton extends StatelessWidget {
  const GoogleSignInButton({super.key, required this.label, required this.onPressed, this.busy = false});

  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  static const logoAsset = 'assets/images/google_g.png';

  @override
  Widget build(BuildContext context) {
    final foreground = AppColors.ink;
    Widget content = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Image.asset(
          logoAsset,
          width: 26,
          height: 26,
          errorBuilder: (_, _, _) => Icon(Icons.account_circle_rounded, size: 28, color: foreground),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: foreground),
          ),
        ),
      ],
    );
    if (busy) {
      content = Shimmer.fromColors(
        baseColor: foreground,
        highlightColor: foreground.withValues(alpha: 0.35),
        child: content,
      );
    }

    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onPressed == null || busy
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onPressed!();
                },
          style: OutlinedButton.styleFrom(
            foregroundColor: foreground,
            backgroundColor: Colors.white,
            side: BorderSide(color: AppColors.muted, width: 2),
            minimumSize: const Size.fromHeight(68),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          child: content,
        ),
      ),
    );
  }
}
