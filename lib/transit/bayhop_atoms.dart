import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as jv;
import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const Color _tr = Colors.transparent;

const List<BoxShadow> _cardShadows = [
  BoxShadow(color: Color(0x0D161513), blurRadius: 10, offset: Offset(0, 2)),
  BoxShadow(color: Color(0x06161513), blurRadius: 2, offset: Offset(0, 1)),
];

const List<BoxShadow> _floatingShadows = [
  BoxShadow(color: Color(0x16161513), blurRadius: 16, offset: Offset(0, 4)),
  BoxShadow(color: Color(0x0A161513), blurRadius: 3, offset: Offset(0, 1)),
];

EdgeInsets _hv(double h, double v) => .symmetric(horizontal: h, vertical: v);

SmoothBorderRadius bayHopSmoothRadius(double radius) =>
    SmoothBorderRadius(cornerRadius: radius, cornerSmoothing: 0.6);

ShapeDecoration bayHopSquircleDecoration({
  Color? color,
  double radius = 16,
  Color? borderColor,
  double borderWidth = 1,
  List<BoxShadow>? shadows,
  SmoothBorderRadius? borderRadius,
}) => ShapeDecoration(
  color: color,
  shadows: shadows,
  shape: SmoothRectangleBorder(
    borderRadius: borderRadius ?? bayHopSmoothRadius(radius),
    side: borderColor == null
        ? BorderSide.none
        : BorderSide(color: borderColor, width: borderWidth),
  ),
);

BoxDecoration _dec(Color? c, double r, [Color? b, List<BoxShadow>? s]) =>
    BoxDecoration(
      color: c,
      borderRadius: .circular(r),
      border: b == null ? null : .all(color: b),
      boxShadow: s,
    );

Widget _dot(double d, Color c, [List<BoxShadow>? s]) => Container(
  width: d,
  height: d,
  decoration: BoxDecoration(color: c, shape: .circle, boxShadow: s),
);

class BayHopLineBullet extends StatelessWidget {
  const BayHopLineBullet({required this.label, required this.color, super.key});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final c = _C.contrastOn(color);
    final st = _T.body(
      size: 11.5,
      weight: .w800,
      color: c,
      letterSpacing: 0.25,
      height: 1,
    );
    const bc = BoxConstraints(minWidth: 46);
    final d = bayHopSquircleDecoration(color: color, radius: 7);
    final t = Text(label, textAlign: .center, style: st);
    return Container(
      constraints: bc,
      padding: _hv(7, 5),
      decoration: d,
      child: t,
    );
  }
}

/// Crisp, tactile warm-paper or elevated-white surface for floating controls,
/// search chrome, and sheets (no frosted glassmorphism blur).
class BayHopSurface extends StatelessWidget {
  const BayHopSurface({
    required this.child,
    this.color = _C.surface,
    this.borderColor = _C.border,
    this.borderRadius,
    this.radius = 16,
    this.boxShadow = _floatingShadows,
    super.key,
  });

  final Widget child;
  final Color color;
  final Color? borderColor;
  final SmoothBorderRadius? borderRadius;
  final double radius;
  final List<BoxShadow>? boxShadow;

  @override
  Widget build(BuildContext context) {
    final r = borderRadius ?? bayHopSmoothRadius(radius);
    final motion = BayHopSurfaceMotionScope.maybeOf(context);
    Widget buildBox({bool inMotion = false}) {
      final shadows = inMotion && boxShadow != null
          ? const [
              BoxShadow(
                color: Color(0x10161513),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ]
          : boxShadow;
      final dec = bayHopSquircleDecoration(
        color: color,
        borderColor: borderColor,
        borderRadius: r,
        shadows: shadows,
      );
      return DecoratedBox(
        key: const ValueKey('bayhop-surface-fill'),
        decoration: dec,
        child: ClipSmoothRect(radius: r, child: child),
      );
    }

    if (motion == null) return buildBox();
    return ValueListenableBuilder<bool>(
      valueListenable: motion,
      builder: (_, moving, _) => buildBox(inMotion: moving),
    );
  }
}

class _Loop extends StatefulWidget {
  const _Loop(this.ms, this.builder, {this.rev = false});
  final int ms;
  final bool rev;
  final Widget Function(double t) builder;
  @override
  State<_Loop> createState() => _LoopState();
}

class _LoopState extends State<_Loop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.ms),
  )..repeat(reverse: widget.rev);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _b(BuildContext _, Widget? _) => widget.builder(_c.value);
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(animation: _c, builder: _b),
  );
}

class BayHopLiveDot extends StatelessWidget {
  const BayHopLiveDot({this.size = 8, this.color = _C.live, super.key});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final s = size;
    final dot = _dot(s, color, [
      BoxShadow(color: color.withValues(alpha: 0.2), spreadRadius: 2.5),
    ]);
    return _Loop(1600, rev: true, (t) {
      final sc = Transform.scale(scale: 1 - 0.16 * t, child: dot);
      final op = Opacity(opacity: (1 - 0.55 * t).clamp(0.0, 1.0), child: sc);
      return SizedBox.square(
        dimension: s,
        child: Center(child: op),
      );
    });
  }
}

class BayHopSkeletonBar extends StatelessWidget {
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
  Widget build(BuildContext context) => _Loop(1350, (t) {
    final s = (t * 2 - 1) * 2;
    const cols = [Color(0xFFE9E4DA), Color(0xFFF6F3EC), Color(0xFFE9E4DA)];
    const stops = [0.25, 0.42, 0.65];
    final (b, e) = (Alignment(-1 - s, 0), Alignment(1 - s, 0));
    final g = LinearGradient(begin: b, end: e, colors: cols, stops: stops);
    final d = BoxDecoration(borderRadius: .circular(radius), gradient: g);
    return Container(width: width, height: height, decoration: d);
  });
}

class BayHopChip extends StatelessWidget {
  const BayHopChip({required this.label, super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final st = _T.body(size: 12, weight: .w600, color: _C.ink2);
    final d = _dec(_C.chipBg, 8);
    return Container(
      padding: _hv(9, 4),
      decoration: d,
      child: Text(label, style: st),
    );
  }
}

class BayHopLogo extends StatelessWidget {
  const BayHopLogo({this.size = 28, super.key});
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: .square(size), painter: const _BayHopMarkPainter());
}

class _BayHopMarkPainter extends CustomPainter {
  const _BayHopMarkPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    Offset o(double x, double y) => Offset(x * s, y * s);
    final arc = Path()
      ..moveTo(20 * s, 66 * s)
      ..quadraticBezierTo(50 * s, 4 * s, 80 * s, 66 * s);
    final arcPaint = Paint()
      ..style = .stroke
      ..strokeWidth = 9.5 * s
      ..strokeCap = .round
      ..color = _C.accent;
    final outerDot = Paint()..color = _C.ink;
    final innerDot = Paint()..color = _w;
    canvas
      ..drawPath(arc, arcPaint)
      ..drawCircle(o(20, 66), 9.5 * s, outerDot)
      ..drawCircle(o(20, 66), 3.6 * s, innerDot)
      ..drawCircle(o(80, 66), 9.5 * s, outerDot)
      ..drawCircle(o(80, 66), 3.6 * s, innerDot);
  }

  @override
  bool shouldRepaint(_BayHopMarkPainter old) => false;
}

class BayHopWordmark extends StatelessWidget {
  const BayHopWordmark({
    this.markSize = 30,
    this.fontSize = 24,
    this.gap = 10,
    super.key,
  });
  final double markSize;
  final double fontSize;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final f = fontSize;
    final st = _T.display(size: f, letterSpacing: -f * 0.04, height: 1);
    return Row(
      mainAxisSize: .min,
      children: [
        BayHopLogo(size: markSize),
        SizedBox(width: gap),
        Text('BayHop', style: st),
      ],
    );
  }
}

Decoration bayHopCardDecoration({double radius = 16}) =>
    bayHopSquircleDecoration(
      color: _C.surface,
      radius: radius,
      borderColor: _C.hairline,
      shadows: _cardShadows,
    );

Widget bayHopCard({
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  double radius = 16,
  bool clip = false,
  Key? key,
}) {
  final content = Padding(padding: padding, child: child);
  final inner = clip
      ? ClipSmoothRect(radius: bayHopSmoothRadius(radius), child: content)
      : content;
  return Container(
    key: key,
    width: .infinity,
    decoration: bayHopCardDecoration(radius: radius),
    child: inner,
  );
}

/// Editorial grouped list container with crisp `1px` border and hairline
/// dividers between rows (replaces stacking floating cards for lists).
Widget bayHopGroupedList({
  required List<Widget> children,
  double radius = 16,
  Color color = _C.surface,
  Key? key,
}) {
  final r = bayHopSmoothRadius(radius);
  return Container(
    key: key,
    width: .infinity,
    decoration: bayHopSquircleDecoration(
      color: color,
      borderColor: _C.hairline,
      borderRadius: r,
    ),
    child: ClipSmoothRect(
      radius: r,
      child: Column(
        crossAxisAlignment: .stretch,
        mainAxisSize: .min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(
                height: 1,
                thickness: 1,
                indent: 14,
                endIndent: 14,
                color: _C.hairline,
              ),
            children[i],
          ],
        ],
      ),
    ),
  );
}

Widget bayHopNoteBanner(
  String text, {
  bool warning = false,
  int? maxLines,
  EdgeInsetsGeometry padding = const EdgeInsets.all(13),
}) {
  final icColor = warning ? _C.warnText : _C.teal;
  final txtColor = warning ? _C.warnText : _C.ink2;
  final bg = warning ? _C.warnSurface : _C.surfaceSubtle;
  final bd = warning ? const Color(0xFFE7D3AA) : _C.hairline;
  final ic = warning ? PhosphorIconsRegular.warning : PhosphorIconsRegular.info;
  final st = _T.body(size: 13, color: txtColor, height: 1.38, weight: .w600);
  final ov = maxLines == null ? null : TextOverflow.ellipsis;
  final t = Text(text, maxLines: maxLines, overflow: ov, style: st);
  final d = bayHopSquircleDecoration(color: bg, radius: 12, borderColor: bd);
  final row = Row(
    crossAxisAlignment: .start,
    spacing: 9,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 1),
        child: Icon(ic, color: icColor, size: 17),
      ),
      Expanded(child: t),
    ],
  );
  return Container(
    width: .infinity,
    padding: padding,
    decoration: d,
    child: row,
  );
}

enum BayHopConfidence { live, verified, estimated, unknown }

BayHopConfidence bayHopConfidenceFromJson(Object? value) =>
    switch (jv.nullableString(value)?.trim().toLowerCase()) {
      'live' => .live,
      'verified' => .verified,
      'unknown' => .unknown,
      _ => .estimated,
    };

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
    final (c, lbl) = switch (confidence) {
      .live => (_C.good, 'Live'),
      .verified => (_C.teal, 'Verified'),
      .estimated => (_C.warnText, 'Estimated'),
      .unknown => (_C.muted, 'Unverified'),
    };
    final st = _T.mono(size: pill ? 10.5 : 11, color: c);
    final row = Row(
      mainAxisSize: .min,
      spacing: pill ? 5 : 6,
      children: [
        _dot(pill ? 6 : 7, c),
        Text(lbl, style: st),
      ],
    );
    if (!pill) return row;
    final d = _dec(_C.surfaceSubtle, 8, _C.hairline);
    return Container(padding: _hv(8, 3.5), decoration: d, child: row);
  }
}

Future<void> showBayHopModalSheet(BuildContext context, Widget child) {
  final wide = MediaQuery.sizeOf(context).width > 600;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _tr,
    barrierColor: const Color(0x52161513),
    constraints: wide ? const BoxConstraints(maxWidth: 560) : null,
    builder: (_) => PointerInterceptor(intercepting: kIsWeb, child: child),
  );
}

class BayHopModalSheetFrame extends StatelessWidget {
  const BayHopModalSheetFrame({
    required this.builder,
    this.scaffoldKey,
    this.initialChildSize = 0.65,
    this.minChildSize = 0.4,
    this.maxChildSize = 0.95,
    super.key,
  });
  final Key? scaffoldKey;
  final double initialChildSize;
  final double minChildSize;
  final double maxChildSize;
  final Widget Function(BuildContext, ScrollController) builder;
  @override
  Widget build(BuildContext context) {
    const topRadius = SmoothBorderRadius.vertical(
      top: SmoothRadius(cornerRadius: 24, cornerSmoothing: 0.6),
    );
    final dec = bayHopSquircleDecoration(
      color: _C.bgTop,
      borderColor: _C.border,
      borderRadius: topRadius,
      shadows: const [
        BoxShadow(
          color: Color(0x22161513),
          blurRadius: 22,
          offset: Offset(0, -6),
        ),
      ],
    );
    Widget inner(BuildContext _, ScrollController sc) {
      final sf = Scaffold(
        key: scaffoldKey,
        backgroundColor: _tr,
        body: Builder(builder: (innerCtx) => builder(innerCtx, sc)),
      );
      final sm = ScaffoldMessenger(child: sf);
      return DecoratedBox(
        decoration: dec,
        child: ClipSmoothRect(radius: topRadius, child: sm),
      );
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: initialChildSize,
      minChildSize: minChildSize,
      maxChildSize: maxChildSize,
      builder: inner,
    );
  }
}

class BayHopSheetHandle extends StatelessWidget {
  const BayHopSheetHandle({super.key});
  @override
  Widget build(BuildContext context) {
    final d = _dec(_C.faintLine, 999);
    const m = EdgeInsets.only(bottom: 10);
    final b = Container(width: 36, height: 4, margin: m, decoration: d);
    return Center(child: b);
  }
}
