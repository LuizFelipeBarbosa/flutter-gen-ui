import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// The map's complete pin vocabulary — seven shapes, no letter
/// glyphs and no legend needed.
enum MapPinKind {
  /// Blue dot with a white ring: where the user is.
  userDot,

  /// Small white dot with an ink ring: where the trip starts.
  origin,

  /// Blue teardrop: where the trip ends.
  destination,

  /// Small white dot ringed in the incoming line's color, sitting on the
  /// polyline: a transfer or intermediate stop.
  transfer,

  /// Purple numbered disc, matching the itinerary sheet's numbering.
  itineraryStop,

  /// Purple diamond: a place selected by a generated MapSpotlight card.
  modelAnnotation,

  /// Small red teardrop: a Google Places search result.
  searchResult,
}

/// Everything needed to draw one pin. Used as the icon cache key.
@immutable
class MapPinSpec {
  const MapPinSpec(
    this.kind, {
    this.sequence,
    this.ringColor,
    this.headingBucket,
  });

  final MapPinKind kind;

  /// The 1-based stop number for [MapPinKind.itineraryStop].
  final int? sequence;

  /// The incoming line color for [MapPinKind.transfer].
  final Color? ringColor;

  /// Travel direction for [MapPinKind.userDot] in 15-degree buckets (0-23,
  /// 0 = north), or null for the plain dot. Baked into the raster because
  /// the web plugin ignores marker rotation for bitmap icons.
  final int? headingBucket;

  /// Teardrops anchor at their tip; discs at their center.
  Offset get anchor => switch (kind) {
    MapPinKind.destination || MapPinKind.searchResult => const Offset(0.5, 1),
    _ => const Offset(0.5, 0.5),
  };

  String cacheKey(double devicePixelRatio) =>
      '${kind.name}:${sequence ?? ''}:${ringColor?.toARGB32() ?? ''}'
      ':${headingBucket ?? ''}:$devicePixelRatio';

  @override
  bool operator ==(Object other) {
    return other is MapPinSpec &&
        other.kind == kind &&
        other.sequence == sequence &&
        other.ringColor == ringColor &&
        other.headingBucket == headingBucket;
  }

  @override
  int get hashCode => Object.hash(kind, sequence, ringColor, headingBucket);
}

/// Rasterizes the pin vocabulary into [BitmapDescriptor]s so markers render
/// identically on web and native — replacing hue-tinted default markers
/// (which lose their glyphs on native) and the old hand-rolled web overlay
/// (which could not receive taps at all).
///
/// Icons rasterize asynchronously; [iconFor] returns null until a pin is
/// ready and notifies listeners when new icons land, so the map simply omits
/// a marker for the frame or two before its icon exists.
class MapPinIconCache extends ChangeNotifier {
  final _icons = <String, BitmapDescriptor>{};
  final _pending = <String>{};
  bool _isDisposed = false;

  /// The rasterized icon for [spec], or null while it is being prepared.
  BitmapDescriptor? iconFor(MapPinSpec spec, double devicePixelRatio) {
    final key = spec.cacheKey(devicePixelRatio);
    final cached = _icons[key];
    if (cached != null) return cached;

    if (_pending.add(key)) {
      unawaited(
        rasterize(spec, devicePixelRatio).then(
          (descriptor) {
            _pending.remove(key);
            if (_isDisposed) return;
            _icons[key] = descriptor;
            notifyListeners();
          },
          onError: (Object error) {
            _pending.remove(key);
            debugPrint('Map pin rasterization failed: $error');
          },
        ),
      );
    }
    return null;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  /// Draws [spec] into PNG bytes at [devicePixelRatio] scale.
  @visibleForTesting
  static Future<BitmapDescriptor> rasterize(
    MapPinSpec spec,
    double devicePixelRatio,
  ) async {
    final size = _sizeFor(spec.kind);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder)
      ..scale(devicePixelRatio, devicePixelRatio);

    _draw(canvas, spec, size);

    final image = await recorder.endRecording().toImage(
      (size.width * devicePixelRatio).ceil(),
      (size.height * devicePixelRatio).ceil(),
    );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    return BitmapDescriptor.bytes(
      byteData!.buffer.asUint8List(),
      imagePixelRatio: devicePixelRatio,
    );
  }

  static Size _sizeFor(MapPinKind kind) => switch (kind) {
    // Sized for the heading wedge; the plain dot centers in the same canvas
    // so the marker anchor never shifts as the user starts/stops moving.
    MapPinKind.userDot => const Size(42, 42),
    MapPinKind.origin => const Size(22, 22),
    MapPinKind.destination => const Size(30, 40),
    MapPinKind.transfer => const Size(17, 17),
    MapPinKind.itineraryStop => const Size(30, 30),
    MapPinKind.modelAnnotation => const Size(28, 28),
    MapPinKind.searchResult => const Size(24, 32),
  };

  static void _draw(ui.Canvas canvas, MapPinSpec spec, Size size) {
    switch (spec.kind) {
      case MapPinKind.userDot:
        final center = size.center(Offset.zero);
        _shadow(canvas, center, 11);
        if (spec.headingBucket case final bucket?) {
          _headingWedge(canvas, center, bucket);
        }
        canvas
          ..drawCircle(center, 11, ui.Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(center, 8, ui.Paint()..color = BayHopColors.aiBlue);

      case MapPinKind.origin:
        final center = size.center(Offset.zero);
        _shadow(canvas, center, 9);
        canvas
          ..drawCircle(center, 9.5, ui.Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(
            center,
            8,
            ui.Paint()
              ..color = BayHopColors.ink
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = 3,
          );

      case MapPinKind.transfer:
        final center = size.center(Offset.zero);
        canvas
          ..drawCircle(center, 7, ui.Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(
            center,
            5.5,
            ui.Paint()
              ..color = spec.ringColor ?? BayHopColors.ink2
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = 2.5,
          );

      case MapPinKind.itineraryStop:
        final center = size.center(Offset.zero);
        _shadow(canvas, center, 13);
        canvas
          ..drawCircle(center, 13, ui.Paint()..color = const Color(0xFFFFFFFF))
          ..drawCircle(center, 11.5, ui.Paint()..color = BayHopColors.aiPurple);
        _number(canvas, center, spec.sequence ?? 0);

      case MapPinKind.modelAnnotation:
        final center = size.center(Offset.zero);
        final diamond = ui.Path()
          ..moveTo(center.dx, 1.5)
          ..lineTo(size.width - 1.5, center.dy)
          ..lineTo(center.dx, size.height - 1.5)
          ..lineTo(1.5, center.dy)
          ..close();
        canvas
          ..drawPath(
            diamond.shift(const Offset(0, 1.5)),
            ui.Paint()
              ..color = const Color(0x30121C26)
              ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3),
          )
          ..drawPath(diamond, ui.Paint()..color = BayHopColors.aiPurple)
          ..drawPath(
            diamond,
            ui.Paint()
              ..color = const Color(0xFFFFFFFF)
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = 2,
          )
          ..drawCircle(
            center,
            3.5,
            ui.Paint()..color = const Color(0xFFFFFFFF),
          );

      case MapPinKind.destination:
        _teardrop(
          canvas,
          size,
          fill: BayHopColors.aiBlue,
          headRadius: 11,
          dotRadius: 4.5,
        );

      case MapPinKind.searchResult:
        _teardrop(
          canvas,
          size,
          fill: BayHopColors.severe,
          headRadius: 8.5,
          dotRadius: 3.5,
        );
    }
  }

  /// Blue chevron just outside the dot's ring, pointing along the user's
  /// travel direction ([bucket] * 15 degrees clockwise from north).
  static void _headingWedge(ui.Canvas canvas, Offset center, int bucket) {
    final wedge = ui.Path()
      ..moveTo(center.dx, center.dy - 19.5)
      ..lineTo(center.dx - 6, center.dy - 9.5)
      ..lineTo(center.dx + 6, center.dy - 9.5)
      ..close();

    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..rotate(bucket * 15 * math.pi / 180)
      ..translate(-center.dx, -center.dy)
      ..drawPath(
        wedge,
        ui.Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = ui.StrokeJoin.round,
      )
      ..drawPath(wedge, ui.Paint()..color = BayHopColors.aiBlue)
      ..restore();
  }

  static void _shadow(ui.Canvas canvas, Offset center, double radius) {
    canvas.drawCircle(
      center.translate(0, 1.5),
      radius,
      ui.Paint()
        ..color = const Color(0x30121C26)
        ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 3),
    );
  }

  static void _number(ui.Canvas canvas, Offset center, int number) {
    final painter = TextPainter(
      text: TextSpan(
        text: number > 99 ? '99+' : '$number',
        style: const TextStyle(
          color: Color(0xFFFFFFFF),
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter
      ..paint(
        canvas,
        center - Offset(painter.width / 2, painter.height / 2),
      )
      ..dispose();
  }

  static void _teardrop(
    ui.Canvas canvas,
    Size size, {
    required Color fill,
    required double headRadius,
    required double dotRadius,
  }) {
    final headCenter = Offset(size.width / 2, headRadius + 2);
    final tip = Offset(size.width / 2, size.height - 1.5);

    final tail = ui.Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(headCenter.dx - headRadius * 0.62, headCenter.dy + 4)
      ..lineTo(headCenter.dx + headRadius * 0.62, headCenter.dy + 4)
      ..close();
    final body = ui.Path.combine(
      ui.PathOperation.union,
      ui.Path()
        ..addOval(Rect.fromCircle(center: headCenter, radius: headRadius)),
      tail,
    );

    canvas
      ..drawPath(
        body,
        ui.Paint()
          ..color = const Color(0x33121C26)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 2.5),
      )
      ..drawPath(body, ui.Paint()..color = fill)
      ..drawPath(
        body,
        ui.Paint()
          ..color = const Color(0xFFFFFFFF)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = 2,
      )
      ..drawCircle(
        headCenter,
        dotRadius,
        ui.Paint()..color = const Color(0xFFFFFFFF),
      );
  }
}
