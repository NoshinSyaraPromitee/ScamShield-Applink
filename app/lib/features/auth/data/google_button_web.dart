import 'package:flutter/widgets.dart';
import 'package:google_sign_in_web/web_only.dart' as web;

/// Google's rendered button. On web, google_sign_in 7.x only allows sign-in
/// from this button; the result arrives on GoogleAuth.webSignIns.
Widget googleRenderedButton() => web.renderButton();
