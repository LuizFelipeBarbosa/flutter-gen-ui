import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rasterizes every pin kind into PNG bytes', () async {
    for (final kind in MapPinKind.values) {
      final descriptor = await MapPinIconCache.rasterize(
        MapPinSpec(
          kind,
          sequence: kind == MapPinKind.itineraryStop ? 4 : null,
          ringColor: kind == MapPinKind.transfer ? BayHopColors.red : null,
        ),
        2,
      );
      expect(
        descriptor,
        isA<BytesMapBitmap>(),
        reason: 'Expected raster bytes for $kind',
      );
      final bitmap = descriptor as BytesMapBitmap;
      expect(bitmap.byteData, isNotEmpty, reason: 'Empty PNG for $kind');
      expect(bitmap.imagePixelRatio, 2);
    }
  });

  test('teardrop kinds anchor at the tip, discs at the center', () {
    expect(
      const MapPinSpec(MapPinKind.destination).anchor,
      const Offset(0.5, 1),
    );
    expect(
      const MapPinSpec(MapPinKind.searchResult).anchor,
      const Offset(0.5, 1),
    );
    expect(
      const MapPinSpec(MapPinKind.userDot).anchor,
      const Offset(0.5, 0.5),
    );
    expect(
      const MapPinSpec(MapPinKind.itineraryStop, sequence: 2).anchor,
      const Offset(0.5, 0.5),
    );
    expect(
      const MapPinSpec(MapPinKind.modelAnnotation).anchor,
      const Offset(0.5, 0.5),
    );
  });

  test('cache keys distinguish sequence, ring color, and pixel ratio', () {
    const base = MapPinSpec(MapPinKind.itineraryStop, sequence: 1);
    const other = MapPinSpec(MapPinKind.itineraryStop, sequence: 2);
    expect(base.cacheKey(2), isNot(other.cacheKey(2)));
    expect(base.cacheKey(2), isNot(base.cacheKey(3)));
    expect(
      base.cacheKey(2),
      const MapPinSpec(
        MapPinKind.itineraryStop,
        sequence: 1,
      ).cacheKey(2),
    );

    const redRing = MapPinSpec(
      MapPinKind.transfer,
      ringColor: Color(0xFFED1C24),
    );
    const blueRing = MapPinSpec(
      MapPinKind.transfer,
      ringColor: Color(0xFF0091D2),
    );
    expect(redRing.cacheKey(2), isNot(blueRing.cacheKey(2)));
  });

  test('cache keys and equality distinguish heading buckets', () {
    const plain = MapPinSpec(MapPinKind.userDot);
    const north = MapPinSpec(MapPinKind.userDot, headingBucket: 0);
    const east = MapPinSpec(MapPinKind.userDot, headingBucket: 6);

    expect(plain.cacheKey(2), isNot(north.cacheKey(2)));
    expect(north.cacheKey(2), isNot(east.cacheKey(2)));
    expect(north, isNot(equals(east)));
    expect(north, const MapPinSpec(MapPinKind.userDot, headingBucket: 0));
  });

  test('rasterizes the user dot with a heading wedge', () async {
    final descriptor = await MapPinIconCache.rasterize(
      const MapPinSpec(MapPinKind.userDot, headingBucket: 9),
      2,
    );

    expect(descriptor, isA<BytesMapBitmap>());
    expect((descriptor as BytesMapBitmap).byteData, isNotEmpty);
  });

  test('iconFor caches and notifies once rasterization completes', () async {
    final cache = MapPinIconCache();
    addTearDown(cache.dispose);
    var notified = 0;
    cache.addListener(() => notified++);

    const spec = MapPinSpec(MapPinKind.userDot);
    expect(cache.iconFor(spec, 2), isNull);

    await _waitFor(() => notified > 0);
    expect(cache.iconFor(spec, 2), isNotNull);
    expect(identical(cache.iconFor(spec, 2), cache.iconFor(spec, 2)), isTrue);
    expect(notified, 1);
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempts = 0; attempts < 200; attempts++) {
    if (condition()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  fail('Condition was not met before the wait limit.');
}
