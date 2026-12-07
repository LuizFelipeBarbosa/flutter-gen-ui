import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

abstract final class BayHopColors {
  // Warm editorial paper & stone surfaces.
  static const bgTop = Color(0xFFF6F4EF);
  static const bgBottom = Color(0xFFEFECE4);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSubtle = Color(0xFFF2EFE8);

  // Charcoal ink hierarchy (WCAG AA on #FFFFFF and #F6F4EF).
  static const ink = Color(0xFF161513);
  static const ink2 = Color(0xFF3E3A35);
  static const muted = Color(0xFF635E56);
  static const faint = Color(0xFF716B62);
  static const faintLine = Color(0xFFCFC8BC);
  static const hairline = Color(0xFFE3DDD3);
  static const border = Color(0xFFDCD6CA);

  // Signature Bay Area brand accents (Golden Gate Vermilion + Bay Slate Teal).
  static const accent = Color(0xFFD44A27);
  static const accentSoft = Color(0x1AD44A27);
  static const teal = Color(0xFF0E5E63);
  static const tealSoft = Color(0x160E5E63);

  // Semantic status colors.
  static const live = Color(0xFF1F7A4C);
  static const good = Color(0xFF1F7A4C);
  static const warn = Color(0xFFC87A00);
  static const warnText = Color(0xFF965B00);
  static const warnSurface = Color(0xFFFDF5E6);
  static const severe = Color(0xFFCC2929);
  static const severeText = Color(0xFFA81E1E);

  // Official Bay Area transit line colors.
  static const red = Color(0xFFED1C24);
  static const yellow = Color(0xFFFFC72C);
  static const orange = Color(0xFFF4922A);
  static const green = Color(0xFF4DB848);
  static const blue = Color(0xFF0091D2);
  static const caltrain = Color(0xFF9B2D3A);

  // Recessed warm stone fill for subtle tags and grouped tracks.
  static const chipBg = Color(0xFFECE7DD);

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
  static const List<FontFeature> _tabular = [FontFeature.tabularFigures()];

  static TextStyle display({
    double size = 20,
    FontWeight weight = FontWeight.w700,
    Color color = BayHopColors.ink,
    double? height,
    double letterSpacing = -0.35,
  }) => GoogleFonts.bricolageGrotesque(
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
    fontFeatures: _tabular,
  );

  // Short semantic presets to keep widget build trees concise and consistent.
  static TextStyle get ink2 => body(color: BayHopColors.ink2, height: 1.4);
  static TextStyle get muted => body(size: 13, color: BayHopColors.muted);
  static TextStyle get faint => body(size: 12, color: BayHopColors.faint);
  static TextStyle get bold => body(weight: FontWeight.w700);
  static TextStyle get bold15 => body(size: 15, weight: FontWeight.w700);
  static TextStyle get label => body(
    size: 11,
    weight: FontWeight.w700,
    color: BayHopColors.faint,
    letterSpacing: 0.75,
  );
  static TextStyle get monoBold =>
      mono(size: 12.5, weight: FontWeight.w700, color: BayHopColors.ink2);
}

abstract final class BayHopResponsive {
  static const double narrowPhoneMax = 360;
  static const double phoneMax = 430;
  static const double tabletMin = 900;
  static const double desktopSidebarWidth = 420;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= tabletMin;

  static bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= narrowPhoneMax;

  static double sidePaddingFor(BuildContext context) =>
      _narrow(context) ? 14 : 16;

  static double resultAreaBottomPaddingFor(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w <= narrowPhoneMax) return 84;
    return w >= tabletMin ? 48 : 120;
  }

  static double actionIconBoxFor(BuildContext context) =>
      _narrow(context) ? 32 : 34;

  static double carouselCardWidthFor(BuildContext context) =>
      _narrow(context) ? 264 : 292;

  static EdgeInsets mapCameraPaddingFor(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final h = size.height;
    final raw = w >= tabletMin
        ? const EdgeInsets.fromLTRB(desktopSidebarWidth + 36, 72, 64, 48)
        : w <= narrowPhoneMax
        ? const EdgeInsets.fromLTRB(48, 112, 48, 240)
        : const EdgeInsets.fromLTRB(52, 116, 52, 340);
    final maxH = w * 0.55;
    final maxV = h * 0.55;
    final hSum = raw.left + raw.right;
    final vSum = raw.top + raw.bottom;
    final hScale = hSum > maxH && hSum > 0 ? maxH / hSum : 1.0;
    final vScale = vSum > maxV && vSum > 0 ? maxV / vSum : 1.0;
    return EdgeInsets.fromLTRB(
      raw.left * hScale,
      raw.top * vScale,
      raw.right * hScale,
      raw.bottom * vScale,
    );
  }
}
