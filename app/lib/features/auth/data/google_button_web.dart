import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google's rendered button. On web, google_sign_in 7.x only allows sign-in
/// from this button; the result arrives on GoogleAuth.webSignIns.
///
/// Google draws it, so only its own options can be set: large, pill-shaped,
/// "Continue with Google", in Bangla or English. Google's largest text is
/// still small, so the button is zoomed 1.3x as a whole to fit [width]. A returning user may instead see Google's
/// personalized `Sign in as <name>` button; Google decides that.
Widget googleRenderedButton({required bool bangla, required double width}) {
  // Google's largest size is still small text for older users, so the whole
  // button is zoomed uniformly. Google gets the unzoomed width (max 400 px).
  const zoom = 1.3;
  final inner = (width / zoom).clamp(200, 400).toDouble();
  return SizedBox(
    width: inner * zoom,
    height: 44 * zoom, // Google's large button is about 40 px tall, plus its focus ring
    child: Transform.scale(
      scale: zoom,
      child: Center(
        child: KeyedSubtree(
          // a new key rebuilds Google's button when the language or width changes
          key: ValueKey('gsi-$bangla-${inner.round()}'),
          child: web.renderButton(
            configuration: web.GSIButtonConfiguration(
              type: web.GSIButtonType.standard,
              theme: web.GSIButtonTheme.outline,
              size: web.GSIButtonSize.large,
              text: web.GSIButtonText.continueWith,
              shape: web.GSIButtonShape.pill,
              logoAlignment: web.GSIButtonLogoAlignment.left,
              minimumWidth: inner,
              locale: bangla ? 'bn' : 'en',
            ),
          ),
        ),
      ),
    ),
  );
}
