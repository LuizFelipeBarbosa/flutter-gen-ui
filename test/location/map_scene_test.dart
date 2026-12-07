import 'package:bayhop/location/location.dart';
import 'package:bayhop/location/map_scene.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

typedef _K = MapPinKind;
typedef _MK = MapPlaceMarkerKind;

const _bay = LatLng(37.789, -122.315);
const _blue = Color(0xFF2244AA);
final _at = DateTime(2026, 7, 6, 12);
final _idle = LocationSnapshot.idle(capturedAt: _at);

LocationCoordinate _pt(double lat, double lng) =>
    LocationCoordinate(latitude: lat, longitude: lng);

MapPlaceMarker _pm(String id, _MK k, [String? lbl, int? seq]) => MapPlaceMarker(
  id: id,
  label: lbl ?? id,
  coordinate: _pt(37.795, -122.393),
  kind: k,
  sequence: seq,
);

LocationSnapshot _fix({double? hdg, double? spd, double acc = 12}) =>
    LocationSnapshot(
      status: LocationSnapshotStatus.available,
      capturedAt: _at,
      fix: UserLocationFix(
        coordinate: _pt(37.7, -122.4),
        accuracyMeters: acc,
        timestamp: _at,
        headingDegrees: hdg,
        speedMetersPerSecond: spd,
      ),
    );

MapRouteOverlay _route({bool dashed = false}) => MapRouteOverlay(
  id: 'route-1',
  segments: [
    MapRouteSegment(
      points: [_pt(37.7, -122.4), _pt(37.8, -122.3)],
      color: _blue,
      dashed: dashed,
    ),
  ],
  markers: [
    MapRouteMarker(
      coordinate: _pt(37.7, -122.4),
      label: 'O',
      kind: MapRouteMarkerKind.origin,
      color: _blue,
    ),
  ],
);

MapCameraDecision _cam({
  LocationSnapshot? s,
  List<MapPlaceMarker> p = const [],
  MapRouteOverlay? o,
  MapFocusRequest? f,
  bool flw = false,
  int id = 0,
}) => mapCameraTargetFor(
  snapshot: s ?? _fix(),
  placeMarkers: p,
  overlay: o,
  focus: f,
  isFollowing: flw,
  lastConsumedFocusId: id,
  fallbackCenter: _bay,
);

MapPinSpec _sp(_K k, {int? seq, Color? ring, int? hdg}) =>
    MapPinSpec(k, sequence: seq, ringColor: ring, headingBucket: hdg);

MapCameraTarget _pts(List<LatLng> pts) =>
    MapCameraTarget.fromPoints(points: pts, fallbackZoom: 12, signature: 't');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final searchM = _pm('p1', _MK.searchResult, 'Ferry Building');

  test('camera priority, polylines, and fromPoints', () {
    final req = MapFocusRequest(id: 7, target: _pt(37.6, -122.5), zoom: 16);
    final f1 = _cam(p: [searchM], o: _route(), f: req, flw: true);
    expect((f1.target.signature, f1.target.zoom), ('focus:7', 16));
    expect(f1.consumedFocusId, 7);

    final f2 = _cam(f: req, flw: true, id: 7);
    expect(f2.target.signature, startsWith('follow:'));
    expect(f2.consumedFocusId, isNull);

    final flw = _cam(p: [searchM], o: _route(), flw: true);
    expect(flw.target.signature, startsWith('follow:'));
    expect(flw.target.latLngOnly, isTrue);

    final rt = _cam(p: [searchM], o: _route());
    expect(rt.target.signature, startsWith('route:route-1:'));
    expect(rt.target.bounds, isNotNull);
    expect(_cam(p: [searchM]).target.signature, startsWith('places:'));

    final fx = _cam();
    expect(fx.target.signature, startsWith('location:'));
    expect(fx.target.zoom, 14.2);

    final fb = _cam(s: _idle);
    expect((fb.target.signature, fb.target.center), ('bay-area', _bay));
    expect(fb.target.zoom, 10);

    final lines = mapPolylinesFor(_route());
    expect(lines, hasLength(2));
    bool isHalo(Polyline l) => l.polylineId.value.endsWith('-halo');
    final halo = lines.singleWhere(isHalo);
    final line = lines.singleWhere((l) => !isHalo(l));
    expect(halo.points, line.points);
    expect((halo.zIndex < line.zIndex, halo.width > line.width), (true, true));
    expect((line.color, line.patterns.isEmpty), (_blue, true));
    for (final p in mapPolylinesFor(_route(dashed: true))) {
      expect(p.patterns, isNotEmpty);
    }
    expect(mapPolylinesFor(null), isEmpty);

    const p1 = LatLng(37.7, -122.4);
    const p2 = LatLng(37.8, -122.3);
    final single = _pts(const [p1]);
    expect((single.bounds, single.center), (null, p1));
    final colocated = _pts(const [p1, p1]);
    expect((colocated.bounds, colocated.center), (null, p1));
    final multi = _pts(const [p1, p2]);
    expect((multi.bounds?.southwest, multi.bounds?.northeast), (p1, p2));
    expect(multi.center.latitude, closeTo(37.75, 1e-9));
    expect(multi.center.longitude, closeTo(-122.35, 1e-9));

    final noAutoLoc = mapCameraTargetFor(
      snapshot: _fix(),
      placeMarkers: const [],
      isFollowing: false,
      lastConsumedFocusId: 0,
      fallbackCenter: _bay,
      allowLocationCenter: false,
    );
    expect(noAutoLoc.target.shouldAnimate, isFalse);
    expect(noAutoLoc.target.signature, 'idle');
  });

  test('pins, circles, and MapPlaceOverlayController layers', () {
    int? hdg(double spd) =>
        mapLocationPinsFor(_fix(hdg: 90, spd: spd)).single.spec.headingBucket;
    expect((hdg(0), hdg(2)), (null, 6));
    expect(mapLocationPinsFor(_idle), isEmpty);
    expect(mapCirclesFor(_idle), isEmpty);
    expect(mapCirclesFor(_fix(acc: 900)), isEmpty);
    expect(mapCirclesFor(_fix()), hasLength(1));

    final saved = _pm('stop-1', _MK.savedItinerary, 'Ferry Building', 2);
    final plain = mapPlacePinsFor([saved]).single;
    expect((plain.title, plain.onTap), ('2. Ferry Building', null));
    MapPlaceMarker? tapped;
    mapPlacePinsFor([
      saved,
    ], onPlaceMarkerTap: (m) => tapped = m).single.onTap!();
    expect(tapped, same(saved));

    final model = _pm('same', _MK.modelAnnotation, 'Ferry Building');
    final pins = mapPlacePinsFor([searchM, model]);
    final sPin = pins.singleWhere((p) => p.spec.kind == _K.searchResult);
    final mPin = pins.singleWhere((p) => p.spec.kind == _K.modelAnnotation);
    expect(mPin.spec, isNot(sPin.spec));

    final c = MapPlaceOverlayController();
    addTearDown(c.dispose);
    final s1 = _pm('s1', _MK.searchResult);
    final s2 = _pm('s2', _MK.searchResult);
    c
      ..showSavedItineraryMarkers([saved])
      ..showSearchResults([s1]);
    expect(c.value, [saved, s1]);
    c.showSearchResults([s2]);
    expect(c.value, [saved, s2]);
    c.clearSearchResults();
    expect(c.value, [saved]);
    c
      ..showModelAnnotations([model])
      ..showSearchResults([s1]);
    expect(c.value, [model, saved, s1]);
    c.clearModelAnnotations();
    expect(c.modelAnnotationMarkers, isEmpty);
    expect(c.value, [saved, s1]);

    final res = MapPlaceMarker.searchResultsFromPlaces([
      PlaceResult(
        id: 'place-1',
        displayName: 'Valid Park',
        formattedAddress: 'Dolores St, San Francisco, CA',
        latitude: 37.7596,
        longitude: -122.4269,
        googleMapsUri: Uri.parse('https://maps.google.com/?cid=1'),
      ),
      const PlaceResult(id: 'p2', displayName: 'No lat', longitude: -122.4269),
      const PlaceResult(id: 'p3', displayName: 'No lng', latitude: 37.7596),
    ]).single;
    expect((res.id, res.label), ('place-1', 'Valid Park'));
    expect((res.kind, res.googleMapsUri != null), (_MK.searchResult, true));
    expect(res.subtitle, 'Dolores St, San Francisco, CA');
  });

  test('MapPinIconCache rasterize, anchors, keys, equality, notify', () async {
    for (final k in _K.values) {
      final spec = _sp(
        k,
        seq: k == _K.itineraryStop ? 4 : null,
        ring: k == _K.transfer ? BayHopColors.red : null,
      );
      final bmp = await MapPinIconCache.rasterize(spec, 2) as BytesMapBitmap;
      expect((bmp.byteData.isNotEmpty, bmp.imagePixelRatio), (true, 2));
    }
    final hdg = await MapPinIconCache.rasterize(_sp(_K.userDot, hdg: 9), 2);
    expect((hdg as BytesMapBitmap).byteData, isNotEmpty);

    const tip = Offset(0.5, 1);
    const ctr = Offset(0.5, 0.5);
    for (final (k, seq, off) in const [
      (_K.destination, null, tip),
      (_K.searchResult, null, tip),
      (_K.userDot, null, ctr),
      (_K.itineraryStop, 2, ctr),
      (_K.modelAnnotation, null, ctr),
    ]) {
      expect(_sp(k, seq: seq).anchor, off);
    }

    final s1 = _sp(_K.itineraryStop, seq: 1);
    final s2 = _sp(_K.itineraryStop, seq: 2);
    expect({s1.cacheKey(2), s2.cacheKey(2), s1.cacheKey(3)}, hasLength(3));
    expect(s1.cacheKey(2), _sp(_K.itineraryStop, seq: 1).cacheKey(2));
    final rKey = _sp(_K.transfer, ring: const Color(0xFFED1C24)).cacheKey(2);
    final bKey = _sp(_K.transfer, ring: const Color(0xFF0091D2)).cacheKey(2);
    expect(rKey, isNot(bKey));

    final u0 = _sp(_K.userDot);
    final uN = _sp(_K.userDot, hdg: 0);
    final uE = _sp(_K.userDot, hdg: 6);
    expect({u0.cacheKey(2), uN.cacheKey(2), uE.cacheKey(2)}, hasLength(3));
    expect((uN == uE, uN == _sp(_K.userDot, hdg: 0)), (false, true));

    final cache = MapPinIconCache();
    addTearDown(cache.dispose);
    var hits = 0;
    cache.addListener(() => hits++);
    expect(cache.iconFor(u0, 2), isNull);
    for (var i = 0; i < 200 && hits == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final icon = cache.iconFor(u0, 2);
    expect((icon != null, identical(icon, cache.iconFor(u0, 2))), (true, true));
    expect(hits, 1);
  });
}
