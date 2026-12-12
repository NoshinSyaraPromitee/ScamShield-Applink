import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google's rendered button. On web, google_sign_in 7.x only allows sign-in
/// from this button; the result arrives on GoogleAuth.webSignIns.
///
/// Google draws it, so only its own options can be set: large, pill-shaped,
/// "Continue with Google", in Bangla or English, as wide as [width]
/// (Google allows at most 400 px). A returning user may instead see Google's
/// personalized `Sign in as <name>` button; Google decides that.
Widget googleRenderedButton({required bool bangla, required double width}) => KeyedSubtree(
      // a new key rebuilds Google's button when the language or width changes
      key: ValueKey('gsi-$bangla-${width.round()}'),
      child: web.renderButton(
        configuration: web.GSIButtonConfiguration(
          type: web.GSIButtonType.standard,
          theme: web.GSIButtonTheme.outline,
          size: web.GSIButtonSize.large,
          text: web.GSIButtonText.continueWith,
          shape: web.GSIButtonShape.pill,
          logoAlignment: web.GSIButtonLogoAlignment.left,
          minimumWidth: width.clamp(200, 400).toDouble(),
          locale: bangla ? 'bn' : 'en',
        ),
      ),
    );
