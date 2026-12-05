import 'package:flutter/painting.dart';

/// Two looks, picked from the age the user gives on first launch.
/// classic: Bengal indigo with kantha stitches, for 60 and over.
/// bright: shades of orange on plain white, for under 60.
enum AppLook { classic, bright }

AppLook lookForAge(int? age) => (age != null && age < 60) ? AppLook.bright : AppLook.classic;

class _Palette {
  const _Palette({
    required this.neel,
    required this.neelDeep,
    required this.neelSoft,
    required this.chalk,
    required this.ink,
    required this.muted,
    required this.line,
    required this.stitch,
    required this.heroHint,
  });

  final Color neel;
  final Color neelDeep;
  final Color neelSoft;
  final Color chalk;
  final Color ink;
  final Color muted;
  final Color line;
  final Color stitch;
  final Color heroHint;
}

/// Brand colours change with the look; red, amber and green carry meaning only
/// (danger, caution, safe) and stay the same in both looks.
abstract final class AppColors {
  static const _classic = _Palette(
    neel: Color(0xFF22306E),
    neelDeep: Color(0xFF151E4A),
    neelSoft: Color(0xFFE3E7F6),
    chalk: Color(0xFFEEF1F8),
    ink: Color(0xFF151A30),
    muted: Color(0xFF5A6380),
    line: Color(0xFFDDE2EE),
    stitch: Color(0xFF8E9BD0),
    heroHint: Color(0xFFC9D0EC),
  );

  static const _bright = _Palette(
    neel: Color(0xFFC2410C),
    neelDeep: Color(0xFF7C2D12),
    neelSoft: Color(0xFFFFEDD5),
    chalk: Color(0xFFFFFFFF),
    ink: Color(0xFF2A1709),
    muted: Color(0xFF7A5543),
    line: Color(0xFFFBD5B5),
    stitch: Color(0xFFFDBA74),
    heroHint: Color(0xFFFFE4CC),
  );

  static AppLook _look = AppLook.classic;
  static _Palette get _p => _look == AppLook.bright ? _bright : _classic;

  static AppLook get look => _look;
  static bool get isBright => _look == AppLook.bright;
  static void use(AppLook look) => _look = look;

  static Color get neel => _p.neel;
  static Color get neelDeep => _p.neelDeep;
  static Color get neelSoft => _p.neelSoft;
  static Color get chalk => _p.chalk;
  static Color get ink => _p.ink;
  static Color get muted => _p.muted;
  static Color get line => _p.line;
  static Color get stitch => _p.stitch;
  static Color get heroHint => _p.heroHint;

  static const paper = Color(0xFFFFFFFF);
  static const danger = Color(0xFFC8372D);
  static const dangerDeep = Color(0xFF9E2A22);
  static const dangerSoft = Color(0xFFFBE4E1);
  static const caution = Color(0xFFD99A00);
  static const cautionDeep = Color(0xFF7A5600);
  static const cautionSoft = Color(0xFFFFF2CC);
  static const safe = Color(0xFF2E7D4F);
  static const safeSoft = Color(0xFFE0F2E7);
}