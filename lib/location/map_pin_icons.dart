import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show PictureRecorder;

import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

enum MapPinKind {
  userDot,
  origin,
  destination,
  transfer,
  itineraryStop,
  modelAnnotation,
  searchResult,
}

@immutable
class MapPinSpec {
  const MapPinSpec(
    this.kind, {
    this.sequence,
    this.ringColor,
    this.headingBucket,
  });
  final MapPinKind kind;
  final int? sequence;
  final Color? ringColor;
  final int? headingBucket;
  Offset get anchor => switch (kind) {
    .destination || .searchResult => const Offset(0.5, 1),
    _ => const Offset(0.5, 0.5),
  };
  String cacheKey(double dpr) =>
      '${kind.name}:${sequence ?? ''}:${ringColor?.toARGB32() ?? ''}'
      ':${headingBucket ?? ''}:$dpr';
  @override
  bool operator ==(Object other) =>
      other is MapPinSpec &&
      (other.kind, other.sequence, other.ringColor, other.headingBucket) ==
          (kind, sequence, ringColor, headingBucket);
  @override
  int get hashCode => Object.hash(kind, sequence, ringColor, headingBucket);
}

class MapPinIconCache extends ChangeNotifier {
  static const _maxIcons = 128;
  final _icons = <String, BitmapDescriptor>{};
  final _pending = <String>{};
  bool _isDisposed = false;
  BitmapDescriptor? iconFor(MapPinSpec spec, double dpr) {
    final k = spec.cacheKey(dpr);
    final hit = _icons.remove(k);
    if (hit != null) return _icons[k] = hit;
    if (_pending.add(k)) unawaited(_load(spec, dpr, k));
    return null;
  }

  Future<void> _load(MapPinSpec spec, double dpr, String k) async {
    try {
      final d = await rasterize(spec, dpr);
      if (_isDisposed) return;
      if (_icons.length >= _maxIcons) _icons.remove(_icons.keys.first);
      _icons[k] = d;
      notifyListeners();
    } on Object catch (e) {
      debugPrint('Map pin rasterization failed: $e');
    } finally {
      _pending.remove(k);
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  @visibleForTesting
  static Future<BitmapDescriptor> rasterize(MapPinSpec spec, double dpr) async {
    final i = spec.kind.index * 2;
    final s = Size(_wh[i].toDouble(), _wh[i + 1].toDouble());
    final rec = PictureRecorder();
    _draw(Canvas(rec)..scale(dpr, dpr), spec, s);
    final pic = rec.endRecording();
    try {
      final img = await pic.toImage(
        (s.width * dpr).ceil(),
        (s.height * dpr).ceil(),
      );
      try {
        final bd = await img.toByteData(format: .png);
        return .bytes(bd!.buffer.asUint8List(), imagePixelRatio: dpr);
      } finally {
        img.dispose();
      }
    } finally {
      pic.dispose();
    }
  }
}

const _white = Color(0xFFFFFFFF);
const _wh = [42, 42, 22, 22, 30, 40, 17, 17, 30, 30, 28, 28, 24, 32];
void _draw(Canvas g, MapPinSpec spec, Size s) {
  final c = s.center(.zero);
  switch (spec.kind) {
    case .userDot:
      _shadow(g, c, 11);
      if (spec.headingBucket case final b?) _wedge(g, c, b);
      _disc(g, c, 11, 8, BayHopColors.teal);
    case .origin:
      _shadow(g, c, 9);
      _disc(g, c, 9.5, 8, BayHopColors.ink, 3);
    case .transfer:
      _disc(g, c, 7, 5.5, spec.ringColor ?? BayHopColors.ink2, 2.5);
    case .itineraryStop:
      _shadow(g, c, 13);
      _disc(g, c, 13, 11.5, BayHopColors.accent);
      _num(g, c, spec.sequence ?? 0);
    case .modelAnnotation:
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: c, width: 20, height: 20),
        const Radius.circular(6),
      );
      g
        ..drawRRect(rect.shift(const Offset(0, 1.5)), _blur(2.5))
        ..drawRRect(rect, _p(BayHopColors.ink))
        ..drawRRect(rect, _p(_white, sw: 2))
        ..drawCircle(c, 3.5, _p(BayHopColors.accent));
    case .destination:
      _drop(g, s, BayHopColors.accent, 11, 4.5);
    case .searchResult:
      _drop(g, s, BayHopColors.ink2, 8.5, 3.5);
  }
}

void _disc(Canvas g, Offset c, double o, double i, Color k, [double? w]) => g
  ..drawCircle(c, o, _p(_white))
  ..drawCircle(c, i, _p(k, sw: w));
void _wedge(Canvas g, Offset c, int b) {
  final w = Path()
    ..moveTo(c.dx, c.dy - 19.5)
    ..lineTo(c.dx - 6, c.dy - 9.5)
    ..lineTo(c.dx + 6, c.dy - 9.5)
    ..close();
  g
    ..save()
    ..translate(c.dx, c.dy)
    ..rotate(b * math.pi / 12)
    ..translate(-c.dx, -c.dy)
    ..drawPath(w, _p(_white, sw: 3)..strokeJoin = .round)
    ..drawPath(w, _p(BayHopColors.teal))
    ..restore();
}

void _shadow(Canvas g, Offset c, double r) =>
    g.drawCircle(c.translate(0, 1.5), r, _blur(3));
Paint _blur(double s) => Paint()
  ..color = const Color(0x30121C26)
  ..maskFilter = .blur(.normal, s);
Paint _p(Color c, {double? sw}) => sw == null
    ? (Paint()..color = c)
    : (Paint()
        ..color = c
        ..style = .stroke
        ..strokeWidth = sw);
void _num(Canvas g, Offset c, int n) {
  final p = TextPainter(
    text: TextSpan(
      text: n > 99 ? '99+' : '$n',
      style: const TextStyle(
        color: _white,
        fontSize: 12.5,
        fontWeight: .w800,
        height: 1,
      ),
    ),
    textDirection: .ltr,
  )..layout();
  p
    ..paint(g, c - Offset(p.width / 2, p.height / 2))
    ..dispose();
}

void _drop(Canvas g, Size s, Color k, double r, double d) {
  final h = Offset(s.width / 2, r + 2);
  final tail = Path()
    ..moveTo(h.dx, s.height - 1.5)
    ..lineTo(h.dx - r * 0.62, h.dy + 4)
    ..lineTo(h.dx + r * 0.62, h.dy + 4)
    ..close();
  final body = Path.combine(
    .union,
    Path()..addOval(.fromCircle(center: h, radius: r)),
    tail,
  );
  g
    ..drawPath(body, _blur(2.5))
    ..drawPath(body, _p(k))
    ..drawPath(body, _p(_white, sw: 2))
    ..drawCircle(h, d, _p(_white));
}
