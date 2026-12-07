import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as jv;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const Color _tr = Colors.transparent;
const List<BoxShadow> _cardShadows = [
  BoxShadow(color: Color(0x0F14181C), blurRadius: 22, offset: Offset(0, 8)),
  BoxShadow(color: Color(0x08141C1C), offset: Offset(0, 1)),
];

EdgeInsets _hv(double h, double v) => .symmetric(horizontal: h, vertical: v);
BoxShadow _sh(Color c, double b, [double y = 0, double sp = 0]) =>
    BoxShadow(color: c, blurRadius: b, spreadRadius: sp, offset: Offset(0, y));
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
      size: 11,
      weight: .w700,
      color: c,
      letterSpacing: 0.2,
      height: 1,
    );
    const bc = BoxConstraints(minWidth: 46);
    final (d, p) = (_dec(color, 7), _hv(6, 4));
    final t = Text(label, textAlign: .center, style: st);
    return Container(constraints: bc, padding: p, decoration: d, child: t);
  }
}

class BayHopFrostedSurface extends StatelessWidget {
  const BayHopFrostedSurface({
    required this.child,
    this.borderRadius = const .all(.circular(24)),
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
    final m = BayHopSurfaceMotionScope.maybeOf(context);
    final body = m == null
        ? _surface(child)
        : ValueListenableBuilder(
            valueListenable: m,
            child: child,
            builder: (_, mv, c) => _surface(c!, inMotion: mv),
          );
    final s = ClipRRect(borderRadius: borderRadius, child: body);
    final bs = boxShadow;
    if (bs == null) return s;
    final d = BoxDecoration(borderRadius: borderRadius, boxShadow: bs);
    return DecoratedBox(decoration: d, child: s);
  }

  Widget _surface(Widget c, {bool inMotion = false}) {
    final a = inMotion ? math.min(opacity + 0.10, 0.97) : opacity;
    final bd = Border.all(color: _w.withValues(alpha: borderOpacity));
    final (bg, r) = (_w.withValues(alpha: a), borderRadius);
    final d = BoxDecoration(color: bg, borderRadius: r, border: bd);
    final flt = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
    final bf = BackdropFilter(filter: flt, child: const SizedBox.expand());
    const kb = ValueKey('frosted-surface-blur');
    const kf = ValueKey('frosted-surface-fill');
    const dt = Duration(milliseconds: 120);
    final bp = Positioned.fill(key: kb, child: bf);
    final f = AnimatedContainer(key: kf, duration: dt, decoration: d, child: c);
    return Stack(children: [if (!inMotion) bp, f]);
  }
}

class BayHopAiSpark extends StatelessWidget {
  const BayHopAiSpark({this.size = 32, this.radius = 10, super.key});
  final double size;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final sh = _sh(_C.aiPurple.withValues(alpha: 0.34), 13, 5);
    final d = _dec(null, radius, null, [sh]).copyWith(gradient: _C.aiGradient);
    final ic = Icon(Icons.auto_awesome, size: size * 0.5, color: _w);
    return Container(width: size, height: size, decoration: d, child: ic);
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
    final dot = _dot(s, color, [_sh(color.withValues(alpha: 0.18), 0, 0, 3)]);
    return _Loop(1400, rev: true, (t) {
      final sc = Transform.scale(scale: 1 - 0.22 * t, child: dot);
      final op = Opacity(opacity: (1 - 0.72 * t).clamp(0.0, 1.0), child: sc);
      final c = Center(child: op);
      return SizedBox.square(dimension: s, child: c);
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
  Widget build(BuildContext context) => _Loop(1250, (t) {
    final s = (t * 2 - 1) * 2;
    const cols = [Color(0xFFE7EBEE), Color(0xFFF5F8F9), Color(0xFFE7EBEE)];
    const stops = [0.25, 0.37, 0.63];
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
    final st = _T.body(size: 12.5, weight: .w600, color: _C.ink2);
    final (d, t) = (_dec(_C.chipBg, 999), Text(label, style: st));
    return Container(padding: _hv(13, 7), decoration: d, child: t);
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
      ..moveTo(22 * s, 64 * s)
      ..quadraticBezierTo(50 * s, -2 * s, 78 * s, 64 * s);
    const cols = [_C.aiBlue, _C.aiPurple];
    final st = Paint()
      ..style = .stroke
      ..strokeWidth = 9 * s
      ..strokeCap = .round
      ..shader = ui.Gradient.linear(o(14, 30), o(86, 66), cols);
    final dots = Paint()..color = _C.ink;
    canvas
      ..drawPath(arc, st)
      ..drawCircle(o(22, 64), 9 * s, dots)
      ..drawCircle(o(78, 64), 9 * s, dots);
  }

  @override
  bool shouldRepaint(_BayHopMarkPainter old) => false;
}

class BayHopWordmark extends StatelessWidget {
  const BayHopWordmark({
    this.markSize = 34,
    this.fontSize = 27,
    this.gap = 12,
    super.key,
  });
  final double markSize;
  final double fontSize;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final f = fontSize;
    final st = _T.display(size: f, letterSpacing: -f * 0.037, height: 1);
    final sh = _C.aiGradient.createShader;
    final t2 = Text('Hop', style: st);
    final hop = ShaderMask(blendMode: .srcIn, shaderCallback: sh, child: t2);
    final (b, t1) = (BayHopLogo(size: markSize), Text('Bay', style: st));
    final k = [b, SizedBox(width: gap), t1, hop];
    return Row(mainAxisSize: .min, children: k);
  }
}

BoxDecoration bayHopCardDecoration({double radius = 22}) =>
    _dec(_C.surface, radius, _C.hairline, _cardShadows);

Widget bayHopCard({
  required Widget child,
  EdgeInsetsGeometry padding = const EdgeInsets.all(16),
  double radius = 22,
  bool clip = false,
  Key? key,
}) => Container(
  key: key,
  width: .infinity,
  padding: padding,
  clipBehavior: clip ? .antiAlias : .none,
  decoration: bayHopCardDecoration(radius: radius),
  child: child,
);

Widget bayHopNoteBanner(
  String text, {
  bool warning = false,
  int? maxLines,
  EdgeInsetsGeometry padding = const EdgeInsets.all(13),
}) {
  final c = warning ? _C.warn : _C.aiBlue;
  final c2 = warning ? _C.warnText : _C.ink2;
  final ic = warning ? Icons.warning_amber_rounded : Icons.info_outline_rounded;
  final st = _T.body(size: 12.5, color: c2, height: 1.35, weight: .w600);
  final ov = maxLines == null ? null : TextOverflow.ellipsis;
  final t = Text(text, maxLines: maxLines, overflow: ov, style: st);
  final d = _dec(c.withValues(alpha: 0.1), 14, c.withValues(alpha: 0.22));
  final k = [Icon(ic, color: c, size: 18), Expanded(child: t)];
  final row = Row(crossAxisAlignment: .start, spacing: 9, children: k);
  final p = padding;
  return Container(width: .infinity, padding: p, decoration: d, child: row);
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
      .verified => (_C.aiBlue, 'Verified'),
      .estimated => (_C.warn, 'Estimated'),
      .unknown => (_C.muted, 'Unknown'),
    };
    final st = _T.body(size: pill ? 10.5 : 11.5, weight: .w700, color: c);
    final k = [_dot(pill ? 6 : 8, c), Text(lbl, style: st)];
    final row = Row(mainAxisSize: .min, spacing: pill ? 5 : 6, children: k);
    if (!pill) return row;
    final d = _dec(c.withValues(alpha: 0.12), 999);
    return Container(padding: _hv(8, 4), decoration: d, child: row);
  }
}

Future<void> showBayHopModalSheet(BuildContext context, Widget child) {
  final wide = MediaQuery.sizeOf(context).width > 600;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _tr,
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
    final dec = BoxDecoration(
      color: _C.surface,
      borderRadius: const .vertical(top: .circular(22)),
      boxShadow: [_sh(const Color(0x2414181C), 24, -8)],
    );
    Widget inner(BuildContext ctx, ScrollController sc) {
      final b = builder(ctx, sc);
      final sf = Scaffold(key: scaffoldKey, backgroundColor: _tr, body: b);
      final sm = ScaffoldMessenger(child: sf);
      return DecoratedBox(decoration: dec, child: sm);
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
    final d = _dec(const Color(0xFF14181C).withValues(alpha: 0.18), 999);
    const m = EdgeInsets.only(bottom: 10);
    final b = Container(width: 40, height: 5, margin: m, decoration: d);
    return Center(child: b);
  }
}
