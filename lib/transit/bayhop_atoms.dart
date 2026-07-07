import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';

/// Shared BayHop building blocks used across the result cards and app shell.
///
/// Keeping the atoms here — line bullets, the frosted surface, the live dot,
/// and the loading shimmer — means every card composes the same primitives
/// and the look stays consistent.

enum BayHopBulletVariant { pill, swatch, dot }

/// A transit line marker. The pill is a filled, auto-contrast chip; the
/// swatch is a small square + label; the dot is a circle + label.
class BayHopLineBullet extends StatelessWidget {
  const BayHopLineBullet({
    required this.label,
    required this.color,
    this.variant = BayHopBulletVariant.pill,
    super.key,
  });

  final String label;
  final Color color;
  final BayHopBulletVariant variant;

  @override
  Widget build(BuildContext context) {
    switch (variant) {
      case BayHopBulletVariant.pill:
        return Container(
          constraints: const BoxConstraints(minWidth: 46),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: BayHopText.body(
              size: 11,
              weight: FontWeight.w700,
              color: BayHopColors.contrastOn(color),
              letterSpacing: 0.2,
              height: 1,
            ),
          ),
        );
      case BayHopBulletVariant.swatch:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 13,
              height: 13,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: BayHopText.body(weight: FontWeight.w600),
              ),
            ),
          ],
        );
      case BayHopBulletVariant.dot:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: BayHopText.body(size: 13, weight: FontWeight.w600),
              ),
            ),
          ],
        );
    }
  }
}

/// A frosted-glass surface (blur + translucent white + highlight border).
/// Used by the search bar and the bottom sheet.
class BayHopFrostedSurface extends StatelessWidget {
  const BayHopFrostedSurface({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blur = 22,
    this.opacity = 0.78,
    this.borderOpacity = 0.8,
    this.boxShadow,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final double opacity;
  final double borderOpacity;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    // While the shell chrome is in motion (sheet drag, map pan) the backdrop
    // blur re-executes every frame, so it is swapped for a slightly more
    // opaque plain fill until the gesture settles. Without a scope (widget
    // tests, modal routes) the surface stays blurred unconditionally.
    final motion = BayHopSurfaceMotionScope.maybeOf(context);
    final surface = ClipRRect(
      borderRadius: borderRadius,
      child: motion == null
          ? _surface(inMotion: false, child: child)
          : ValueListenableBuilder<bool>(
              valueListenable: motion,
              child: child,
              builder: (context, inMotion, child) =>
                  _surface(inMotion: inMotion, child: child!),
            ),
    );

    final shadows = boxShadow;
    if (shadows == null) return surface;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: borderRadius, boxShadow: shadows),
      child: surface,
    );
  }

  Widget _surface({required bool inMotion, required Widget child}) {
    // The fill sits in a Stack sibling above the blur (rather than inside
    // the BackdropFilter) so the AnimatedContainer keeps its element — and
    // its color tween — when the blur layer mounts or unmounts.
    final fillAlpha = inMotion ? math.min(opacity + 0.10, 0.97) : opacity;
    return Stack(
      children: [
        if (!inMotion)
          Positioned.fill(
            key: const ValueKey('frosted-surface-blur'),
            child: BackdropFilter(
              filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: const SizedBox.expand(),
            ),
          ),
        AnimatedContainer(
          key: const ValueKey('frosted-surface-fill'),
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: fillAlpha),
            borderRadius: borderRadius,
            border: Border.all(
              color: Colors.white.withValues(alpha: borderOpacity),
            ),
          ),
          child: child,
        ),
      ],
    );
  }
}

/// The blue→purple gradient sparkle that marks "generative" moments.
class BayHopAiSpark extends StatelessWidget {
  const BayHopAiSpark({this.size = 32, this.radius = 10, super.key});

  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: BayHopColors.aiGradient,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: BayHopColors.aiPurple.withValues(alpha: 0.34),
            blurRadius: 13,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Icon(Icons.auto_awesome, size: size * 0.5, color: Colors.white),
    );
  }
}

/// A pulsing "live" dot with a soft halo ring.
class BayHopLiveDot extends StatefulWidget {
  const BayHopLiveDot({
    this.size = 8,
    this.color = BayHopColors.live,
    super.key,
  });

  final double size;
  final Color color;

  @override
  State<BayHopLiveDot> createState() => _BayHopLiveDotState();
}

class _BayHopLiveDotState extends State<BayHopLiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary keeps the ~60fps pulse from dirtying the surrounding
    // layer (which would force every frosted surface above the map to
    // re-blur each tick).
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final scale = 1 - 0.22 * t;
          final opacity = 1 - 0.72 * t;
          return SizedBox(
            width: widget.size,
            height: widget.size,
            child: Center(
              child: Opacity(
                opacity: opacity.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale,
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: widget.color.withValues(alpha: 0.18),
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A shimmering placeholder bar for the "Generating…" state.
class BayHopSkeletonBar extends StatefulWidget {
  const BayHopSkeletonBar({
    required this.width,
    required this.height,
    this.radius = 6,
    super.key,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<BayHopSkeletonBar> createState() => _BayHopSkeletonBarState();
}

class _BayHopSkeletonBarState extends State<BayHopSkeletonBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // RepaintBoundary isolates the shimmer's continuous repaints; see
    // BayHopLiveDot above.
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final shift = (_controller.value * 2 - 1) * 2;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(-1 - shift, 0),
                end: Alignment(1 - shift, 0),
                colors: const [
                  Color(0xFFE7EBEE),
                  Color(0xFFF5F8F9),
                  Color(0xFFE7EBEE),
                ],
                stops: const [0.25, 0.37, 0.63],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A quiet rounded chip used for compact transit metadata.
class BayHopChip extends StatelessWidget {
  const BayHopChip({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: BayHopText.body(
          size: 12.5,
          weight: FontWeight.w600,
          color: BayHopColors.ink2,
        ),
      ),
    );
  }
}

/// How the [BayHopLogo] hop mark is colored.
enum BayHopLogoStyle {
  /// Gradient arc + ink stop dots — the default mark for light surfaces.
  gradient,

  /// Brighter gradient arc + white stop dots — for dark surfaces.
  onDark,

  /// A single flat color for the whole mark — favicon / tiny / monochrome use.
  mono,
}

/// The BayHop "hop" mark: a journey arc between two stop dots, carrying the
/// blue→purple GenUI gradient — "two stops, one hop".
///
/// Transcribed verbatim from `BayHop Logo.dc.html`: the `M22 64 Q50 -2 78 64`
/// arc (stroke-width 9, round caps) with r9 stop dots, all in a 0–100 design
/// space scaled to [size].
class BayHopLogo extends StatelessWidget {
  const BayHopLogo({
    this.size = 28,
    this.style = BayHopLogoStyle.gradient,
    this.monoColor = BayHopColors.ink,
    super.key,
  });

  final double size;
  final BayHopLogoStyle style;

  /// Arc + dot color when [style] is [BayHopLogoStyle.mono].
  final Color monoColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _BayHopMarkPainter(style: style, monoColor: monoColor),
    );
  }
}

class _BayHopMarkPainter extends CustomPainter {
  _BayHopMarkPainter({required this.style, required this.monoColor});

  final BayHopLogoStyle style;
  final Color monoColor;

  // Brighter gradient used on dark backgrounds (BayHop Logo.dc.html · F4).
  static const _onDarkA = Color(0xFF19A9E8);
  static const _onDarkB = Color(0xFF7E6FF0);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100; // 0–100 design space → pixels.

    final arc = Path()
      ..moveTo(22 * s, 64 * s)
      ..quadraticBezierTo(50 * s, -2 * s, 78 * s, 64 * s);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9 * s
      ..strokeCap = StrokeCap.round;
    final dots = Paint()..style = PaintingStyle.fill;

    switch (style) {
      case BayHopLogoStyle.gradient:
        stroke.shader = _arcShader(
          s,
          BayHopColors.aiBlue,
          BayHopColors.aiPurple,
        );
        dots.color = BayHopColors.ink;
      case BayHopLogoStyle.onDark:
        stroke.shader = _arcShader(s, _onDarkA, _onDarkB);
        dots.color = Colors.white;
      case BayHopLogoStyle.mono:
        stroke.color = monoColor;
        dots.color = monoColor;
    }

    canvas
      ..drawPath(arc, stroke)
      ..drawCircle(Offset(22 * s, 64 * s), 9 * s, dots)
      ..drawCircle(Offset(78 * s, 64 * s), 9 * s, dots);
  }

  // Gradient vector (14,30)→(86,66) — the F1 `hopA` linear.
  Shader _arcShader(double s, Color a, Color b) => ui.Gradient.linear(
    Offset(14 * s, 30 * s),
    Offset(86 * s, 66 * s),
    [a, b],
  );

  @override
  bool shouldRepaint(_BayHopMarkPainter old) =>
      old.style != style || old.monoColor != monoColor;
}

/// The horizontal BayHop lockup: the [BayHopLogo] mark + the "BayHop" wordmark
/// in Space Grotesk 700. On light surfaces "Hop" carries the AI gradient (the
/// design's F3 small lockup); on dark the whole word reads light (F4).
class BayHopWordmark extends StatelessWidget {
  const BayHopWordmark({
    this.markSize = 34,
    this.fontSize = 27,
    this.gap = 12,
    this.gradientHop = true,
    this.onDark = false,
    super.key,
  });

  final double markSize;
  final double fontSize;
  final double gap;

  /// Paint "Hop" with the AI gradient. Ignored when [onDark] is true.
  final bool gradientHop;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final wordStyle = BayHopText.display(
      size: fontSize,
      color: onDark ? const Color(0xFFEDF1F3) : BayHopColors.ink,
      letterSpacing: -fontSize * 0.037, // ≈ -1px at 27pt (design lockup).
      height: 1,
    );

    final Widget word;
    if (gradientHop && !onDark) {
      word = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Bay', style: wordStyle),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback: (bounds) =>
                BayHopColors.aiGradient.createShader(bounds),
            child: Text('Hop', style: wordStyle),
          ),
        ],
      );
    } else {
      word = Text('BayHop', style: wordStyle);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        BayHopLogo(
          size: markSize,
          style: onDark ? BayHopLogoStyle.onDark : BayHopLogoStyle.gradient,
        ),
        SizedBox(width: gap),
        word,
      ],
    );
  }
}

/// The white rounded card surface every result card sits on.
BoxDecoration bayHopCardDecoration({double radius = 22}) => BoxDecoration(
  color: BayHopColors.surface,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: BayHopColors.hairline),
  boxShadow: const [
    BoxShadow(
      color: Color(0x0F14181C),
      blurRadius: 22,
      offset: Offset(0, 8),
    ),
    BoxShadow(color: Color(0x08141C1C), offset: Offset(0, 1)),
  ],
);

/// How strongly a generated card's facts are grounded in a live source.
enum BayHopConfidence {
  /// Backed by a live, just-fetched source (e.g. a resolved route).
  live,

  /// A verified, curated fact.
  verified,

  /// A model estimate that has not been independently verified.
  estimated,

  /// No confidence signal was provided.
  unknown,
}

/// Parses a model-supplied confidence value, defaulting to
/// [BayHopConfidence.estimated].
BayHopConfidence bayHopConfidenceFromJson(Object? value) {
  return switch (json_value.nullableString(value)?.trim().toLowerCase()) {
    'live' => BayHopConfidence.live,
    'verified' => BayHopConfidence.verified,
    'unknown' => BayHopConfidence.unknown,
    _ => BayHopConfidence.estimated,
  };
}

/// A small dot + label marking how grounded a card's facts are.
///
/// [pill] wraps the badge in a translucent rounded background (the compact
/// experience-card look); the default is the bare dot + label.
class BayHopConfidenceBadge extends StatelessWidget {
  const BayHopConfidenceBadge({
    required this.confidence,
    this.pill = false,
    super.key,
  });

  final BayHopConfidence confidence;
  final bool pill;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (confidence) {
      BayHopConfidence.live => (BayHopColors.good, 'Live'),
      BayHopConfidence.verified => (BayHopColors.aiBlue, 'Verified'),
      BayHopConfidence.estimated => (BayHopColors.warn, 'Estimated'),
      BayHopConfidence.unknown => (BayHopColors.muted, 'Unknown'),
    };

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: pill ? 6 : 8,
          height: pill ? 6 : 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        SizedBox(width: pill ? 5 : 6),
        Text(
          label,
          style: BayHopText.body(
            size: pill ? 10.5 : 11.5,
            weight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
    if (!pill) return content;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: content,
    );
  }
}
