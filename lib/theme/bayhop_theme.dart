import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';
import 'package:google_fonts/google_fonts.dart';

FThemeData buildBayHopForuiTheme({bool touch = true}) {
  final colors = FColors(
    brightness: Brightness.light,
    systemOverlayStyle: SystemUiOverlayStyle.dark,
    barrier: const Color(0x4D161513),
    background: BayHopColors.bgTop,
    foreground: BayHopColors.ink,
    primary: BayHopColors.ink,
    primaryForeground: BayHopColors.surface,
    secondary: BayHopColors.chipBg,
    secondaryForeground: BayHopColors.ink,
    muted: BayHopColors.surfaceSubtle,
    mutedForeground: BayHopColors.muted,
    destructive: BayHopColors.severe,
    destructiveForeground: BayHopColors.surface,
    error: BayHopColors.severe,
    errorForeground: BayHopColors.surface,
    card: BayHopColors.surface,
    border: BayHopColors.hairline,
  );

  final bodyFamily = GoogleFonts.hankenGrotesk().fontFamily!;
  final displayFamily = GoogleFonts.bricolageGrotesque(
    fontWeight: FontWeight.w700,
  ).fontFamily!;

  final typography = FTypography(
    display: FTypeface.inherit(
      colors: colors,
      touch: touch,
      fontFamily: displayFamily,
    ),
    body: FTypeface.inherit(
      colors: colors,
      touch: touch,
      fontFamily: bodyFamily,
    ),
  );

  const radii = FBorderRadius(
    md: BorderRadius.all(Radius.circular(12)),
    lg: BorderRadius.all(Radius.circular(16)),
    xl: BorderRadius.all(Radius.circular(20)),
    xl2: BorderRadius.all(Radius.circular(24)),
    xl3: BorderRadius.all(Radius.circular(28)),
  );

  final style =
      FStyle.inherit(
        colors: colors,
        typography: typography,
        touch: touch,
      ).copyWith(
        borderRadius: radii,
        shadow: const [
          BoxShadow(
            color: Color(0x12161513),
            blurRadius: 12,
            offset: Offset(0, 3),
          ),
        ],
      );

  return FThemeData(
    debugLabel: 'BayHop Editorial Light',
    colors: colors,
    typography: typography,
    style: style,
    touch: touch,
  );
}

ThemeData buildBayHopMaterialTheme(FThemeData fTheme) {
  final base = fTheme.toApproximateMaterialTheme();
  final squircle12 = SmoothRectangleBorder(
    borderRadius: SmoothBorderRadius(cornerRadius: 12, cornerSmoothing: 0.6),
  );
  final squircle10 = SmoothRectangleBorder(
    borderRadius: SmoothBorderRadius(cornerRadius: 10, cornerSmoothing: 0.6),
  );

  return base.copyWith(
    colorScheme: const ColorScheme.light(
      primary: BayHopColors.ink,
      primaryContainer: BayHopColors.chipBg,
      onPrimaryContainer: BayHopColors.ink,
      secondary: BayHopColors.teal,
      onSecondary: BayHopColors.surface,
      secondaryContainer: BayHopColors.surfaceSubtle,
      onSecondaryContainer: BayHopColors.ink,
      tertiary: BayHopColors.accent,
      onTertiary: BayHopColors.surface,
      error: BayHopColors.severe,
      onSurface: BayHopColors.ink,
      onSurfaceVariant: BayHopColors.muted,
      outline: BayHopColors.border,
      outlineVariant: BayHopColors.hairline,
    ),
    scaffoldBackgroundColor: BayHopColors.bgTop,
    textTheme: GoogleFonts.hankenGroteskTextTheme(base.textTheme).apply(
      bodyColor: BayHopColors.ink,
      displayColor: BayHopColors.ink,
    ),
    dividerColor: BayHopColors.hairline,
    dividerTheme: const DividerThemeData(
      color: BayHopColors.hairline,
      thickness: 1,
      space: 1,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: BayHopColors.ink,
        foregroundColor: BayHopColors.surface,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: squircle12,
        textStyle: BayHopText.body(weight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: BayHopColors.ink,
        backgroundColor: BayHopColors.surface,
        side: const BorderSide(color: BayHopColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: squircle12,
        textStyle: BayHopText.body(weight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: BayHopColors.ink,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: squircle10,
        textStyle: BayHopText.body(size: 13.5, weight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: BayHopColors.surface,
      selectedColor: BayHopColors.ink,
      secondarySelectedColor: BayHopColors.ink,
      disabledColor: BayHopColors.surfaceSubtle,
      surfaceTintColor: Colors.transparent,
      side: const BorderSide(color: BayHopColors.hairline),
      shape: squircle10,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      labelStyle: BayHopText.body(
        size: 13,
        weight: FontWeight.w600,
        color: BayHopColors.ink2,
      ),
      secondaryLabelStyle: BayHopText.body(
        size: 13,
        weight: FontWeight.w600,
        color: BayHopColors.surface,
      ),
      checkmarkColor: BayHopColors.surface,
      iconTheme: const IconThemeData(color: BayHopColors.ink2, size: 15),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BayHopColors.ink
              : BayHopColors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BayHopColors.surface
              : BayHopColors.ink2,
        ),
        side: WidgetStateProperty.all(
          const BorderSide(color: BayHopColors.border),
        ),
        shape: WidgetStateProperty.all(squircle10),
        textStyle: WidgetStateProperty.all(
          BayHopText.body(size: 13, weight: FontWeight.w600),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: BayHopColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      hintStyle: BayHopText.body(size: 15, color: BayHopColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BayHopColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BayHopColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: BayHopColors.ink, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: BayHopColors.ink,
      contentTextStyle: BayHopText.body(
        size: 13.5,
        color: BayHopColors.surface,
      ),
      actionTextColor: const Color(0xFFFFB29B),
      behavior: SnackBarBehavior.floating,
      shape: squircle12,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: BayHopColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: SmoothRectangleBorder(
        borderRadius: SmoothBorderRadius(
          cornerRadius: 18,
          cornerSmoothing: 0.6,
        ),
        side: const BorderSide(color: BayHopColors.hairline),
      ),
      titleTextStyle: BayHopText.display(size: 19),
      contentTextStyle: BayHopText.ink2,
    ),
    iconTheme: const IconThemeData(color: BayHopColors.ink, size: 20),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: BayHopColors.ink,
    ),
  );
}
