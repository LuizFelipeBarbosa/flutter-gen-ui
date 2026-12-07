import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class BayHopColors {
  static const bgTop = Color(0xFFEEF2F4);
  static const bgBottom = Color(0xFFE6EBEE);
  static const surface = Color(0xFFFFFFFF);

  static const ink = Color(0xFF16191C);
  static const ink2 = Color(0xFF39424A);
  static const muted = Color(0xFF7A828A);
  static const faint = Color(0xFF9AA2A9);
  static const faintLine = Color(0xFFBAC1C7);
  static const hairline = Color(0x0D14181C);

  static const aiBlue = Color(0xFF0091D2);
  static const aiPurple = Color(0xFF5A4BE0);

  static const live = Color(0xFF2E9E5B);
  static const good = Color(0xFF2E9E5B);
  static const warn = Color(0xFFE8920B);
  static const warnText = Color(0xFFB07400);
  static const severe = Color(0xFFED1C24);
  static const severeText = Color(0xFFC81C23);

  static const red = Color(0xFFED1C24);
  static const yellow = Color(0xFFFFC72C);
  static const orange = Color(0xFFF4922A);
  static const green = Color(0xFF4DB848);
  static const blue = Color(0xFF0091D2);
  static const caltrain = Color(0xFF9B2D3A);

  static const chipBg = Color(0x1C76808A);

  static const aiGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [aiBlue, aiPurple],
  );

  static const bgGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [bgTop, bgBottom],
  );

  static Color contrastOn(Color background) {
    double ch(double c) => c <= 0.03928
        ? c / 12.92
        : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    final lum =
        0.2126 * ch(background.r) +
        0.7152 * ch(background.g) +
        0.0722 * ch(background.b);
    return lum > 0.55 ? ink : Colors.white;
  }
}

abstract final class BayHopText {
  static TextStyle display({
    double size = 20,
    FontWeight weight = FontWeight.w700,
    Color color = BayHopColors.ink,
    double? height,
    double letterSpacing = -0.2,
  }) => GoogleFonts.spaceGrotesk(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  static TextStyle body({
    double size = 14,
    FontWeight weight = FontWeight.w500,
    Color color = BayHopColors.ink,
    double? height,
    double? letterSpacing,
  }) => GoogleFonts.hankenGrotesk(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  static TextStyle mono({
    double size = 12,
    FontWeight weight = FontWeight.w600,
    Color color = BayHopColors.muted,
    double? height,
    double? letterSpacing,
  }) => GoogleFonts.jetBrainsMono(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );

  // Short semantic presets to keep widget build trees concise and consistent.
  static TextStyle get ink2 => body(color: BayHopColors.ink2, height: 1.35);
  static TextStyle get muted => body(size: 12.5, color: BayHopColors.muted);
  static TextStyle get faint => body(size: 11.5, color: BayHopColors.faint);
  static TextStyle get bold => body(weight: FontWeight.w700);
  static TextStyle get bold15 => body(size: 15, weight: FontWeight.w700);
  static TextStyle get label => body(
    size: 10.5,
    weight: FontWeight.w800,
    color: BayHopColors.faint,
    letterSpacing: 0.6,
  );
  static TextStyle get monoBold =>
      mono(size: 12.5, weight: FontWeight.w700, color: BayHopColors.ink2);
}

abstract final class BayHopResponsive {
  static const double narrowPhoneMax = 360;
  static const double phoneMax = 430;
  static const double tabletMin = 900;

  static bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= narrowPhoneMax;

  static double sidePaddingFor(BuildContext context) =>
      _narrow(context) ? 14 : 16;

  static double resultAreaBottomPaddingFor(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w <= narrowPhoneMax) return 84;
    return w >= tabletMin ? 160 : 120;
  }

  static double actionIconBoxFor(BuildContext context) =>
      _narrow(context) ? 32 : 34;

  static double carouselCardWidthFor(BuildContext context) =>
      _narrow(context) ? 264 : 292;

  static EdgeInsets mapCameraPaddingFor(BuildContext context) =>
      _narrow(context)
      ? const EdgeInsets.fromLTRB(52, 116, 52, 240)
      : const EdgeInsets.fromLTRB(52, 116, 52, 360);
}
