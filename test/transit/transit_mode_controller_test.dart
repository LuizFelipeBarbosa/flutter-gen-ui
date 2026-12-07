import 'dart:async';
import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

typedef _P = LocationCoordinate;
typedef _M = DirectionsTravelMode;
typedef _S = DirectionsRouteStep;

void main() {
  const db = 'Downtown Berkeley';
  final sfO = _pt(37.76132, -122.42405);
  final sfD = _pt(37.75965, -122.42692);
  final walkRt = _rt(.walk, [sfO, _pt(37.7605, -122.4255), sfD]);
  final driveRt = _rt(.drive, [sfO, sfD]);
  final trPts = [_pt(38.5, -120.2), _pt(40.7, -120.95)];
  final trStep = _S(
    travelMode: 'TRANSIT',
    durationMinutes: 58,
    transitLineId: 'bart-red',
    points: trPts,
  );
  final trRt = _rt(.transit, trPts, [trStep]);
  void eq(Object? a, Object? b) => expect(a, b);
  void ready(_H h) => eq([h.ov != null, h.unavail], [true, false]);

  test('sendMessage clears state; selection & saved itinerary', () async {
    final h = _H();
    const emptyOv = MapRouteOverlay(id: 'x', segments: [], markers: []);
    h.places.showSearchResults([
      MapPlaceMarker(
        id: 'p1',
        label: 'P1',
        coordinate: _pt(37.78, -122.4),
        kind: .searchResult,
      ),
    ]);
    h.c.routeOverlay.value = emptyOv;
    h.c.routePreviewUnavailable.value = true;
    h.c.sendMessage('$db to SFO');
    await _pump();
    eq([h.ov, h.unavail, h.places.searchResultMarkers], [null, false, isEmpty]);
    expect(h.model.promptLog.single, contains('Request: $db to SFO'));
    h.c.handleJourneySelected(_j(db, 'SFO'));
    ready(h);
    h.c.handleJourneySelected(_j('Atlantis Central', 'Narnia Junction'));
    eq([h.ov, h.unavail], [null, true]);
    final empty = _H();
    await empty.c.routeSavedItinerary();
    await _pump();
    expect(empty.model.promptLog, isEmpty);
    final hs = _H(_stops);
    await hs.c.routeSavedItinerary();
    await _pump();
    final p = hs.model.promptLog.single;
    expect(p, contains('Request: ${transitRouteRequestFor(_stops)!}'));
    const exp =
        'Saved itinerary transit planner status: available | '
        'Ordered saved-itinerary planner facts JSON | '
        '"component": "TransitItinerary" | '
        'Render exactly one TransitItinerary | '
        'copy the supplied component JSON exactly';
    for (final s in exp.split(' | ')) {
      expect(p, contains(s));
    }
  });

  test('selection upgrades, caches, fallback, walk/drive, coords', () async {
    final h = _H(const [], (_) async => trRt);
    final j = _j(db, 'SFO');
    h.c.handleJourneySelected(j);
    final synth = h.ov;
    expect(synth, isNotNull);
    await _pump();
    final up = h.ov!;
    expect(up, isNot(same(synth)));
    eq([up.id, h.dirs.fetchCount], [transitJourneyOverlayId(j), 1]);
    eq(h.dirs.requestedModes, [_M.transit]);
    expect(up.segments.single.points.first.latitude, closeTo(38.5, 1e-9));
    h.c.handleJourneySelected(j);
    await _pump();
    eq([h.dirs.fetchCount, h.ov], [1, same(up)]);
    Future<DirectionsRoute> err(_M _) =>
        Future.error(const GoogleDirectionsException('q'));
    final f = _H(const [], err);
    f.c.handleJourneySelected(j);
    final kept = f.ov;
    await _pump();
    eq([f.ov, f.unavail], [same(kept), false]);

    Future<DirectionsRoute> pick(_M m) async =>
        m == .walk ? walkRt : (m == .drive ? driveRt : trRt);
    final m = _H(const [], pick);
    final hop = _j('Tartine Bakery', 'Dolores Park');
    m.sel(hop, .walk, sfO, sfD);
    final prov = m.ov!;
    final ps = prov.segments.single;
    eq([m.unavail, prov.id.endsWith(':walk')], [false, true]);
    eq([ps.dashed, ps.points.length], [true, 2]);
    await _pump();
    final wUp = m.ov!;
    final ws = wUp.segments.single;
    eq([wUp.id, ws.dashed, ws.points.length], [prov.id, true, 3]);
    eq(m.dirs.requestedModes, [_M.walk]);
    m.sel(hop, .drive, sfO, sfD);
    await _pump();
    eq([m.dirs.fetchCount, m.ov!.id != wUp.id], [2, true]);
    eq(m.ov!.segments.single.dashed, false);
    m.sel(hop, .walk, sfO, sfD);
    await _pump();
    eq([m.dirs.fetchCount, m.ov!.id], [2, wUp.id]);
    final sp = _j('Praca da Se', 'Beco do Batman');
    m.sel(sp, .transit, _pt(-23.5503, -46.6339), _pt(-23.5588, -46.6889));
    ready(m);
    await _pump();
    eq(m.dirs.requestedModes.last, _M.transit);
    m.c.handleJourneySelected(_j(db, 'SFO', true));
    ready(m);
    await _pump();
    eq(m.dirs.fetchCount, 4);
  });

  test('dispose during upgrade; stale saved itinerary ignored', () async {
    final dirGate = Completer<DirectionsRoute>();
    final h1 = _H(const [], (_) => dirGate.future);
    h1.c.handleJourneySelected(_j(db, 'SFO'));
    h1.dispose();
    dirGate.complete(trRt);
    await _pump();
    final trGate = Completer<GoogleRoutesTransitJourney>();
    final h2 = _H(_stops, null, () => trGate.future);
    final pending = h2.c.routeSavedItinerary();
    h2.c.sendMessage('Newer direct request');
    final tc = FakeTransitRouteClient();
    trGate.complete(await tc.fetchBestRoute(origin: sfO, destination: sfD));
    await pending;
    await _pump();
    eq(h2.model.promptLog.length, 1);
    expect(h2.model.promptLog.single, contains('Newer direct request'));
  });
}

_P _pt(double lat, double lng) => _P(latitude: lat, longitude: lng);
Future<void> _pump() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

DirectionsRoute _rt(_M m, List<_P> pts, [List<_S> s = const []]) =>
    DirectionsRoute(
      mode: m,
      durationMinutes: 12,
      distanceMeters: 900,
      overviewPoints: pts,
      steps: s,
    );
ItineraryStop _st(String id, String t, double la, double lo) => ItineraryStop(
  localId: id,
  title: t,
  address: 'SF',
  latitude: la,
  longitude: lo,
);
final List<ItineraryStop> _stops = [
  _st('s1', 'Coffee', 37.776, -122.408),
  _st('s2', 'Museum', 37.7857, -122.4011),
];
TransitJourney _j(String f, String t, [bool empty = false]) {
  final l = empty
      ? ''
      : '{"type":"ride", "line":"bart-red", "from":"$f", "to":"$t", "mins":58}';
  const s1 =
      ',"depart":"9:05","arrive":"10:03","duration":58,"recommended":true';
  final s = '{"from":"$f","to":"$t"$s1,"legs":[$l]}';
  return TransitJourney.fromJson(jsonDecode(s) as Map<String, Object?>);
}

class _H {
  _H([
    List<ItineraryStop> stops = const [],
    Future<DirectionsRoute> Function(_M)? d,
    Future<GoogleRoutesTransitJourney> Function()? t,
  ]) : dirs = FakeDirectionsClient(
         onFetch: (_, _, m) =>
             d?.call(m) ??
             Future.error(const GoogleDirectionsException('none')),
       ) {
    final loc = ValueNotifier<LocationSnapshot>(.idle(capturedAt: testNow()));
    final it = ItineraryController()..replaceAll(stops);
    final tr = FakeTransitRouteClient(
      onFetch: t == null ? null : (_, _, _, _, _) => t(),
    );
    c = TransitModeController(
      locationListenable: loc,
      itineraryController: it,
      placeOverlayController: places,
      transitPlanner: SavedItineraryTransitPlanner(client: tr),
      directionsClient: dirs,
      currentTime: testNow,
      modelClientBuilder: ({required systemPrompt}) =>
          model = ScriptedModelClient(systemPrompt: systemPrompt),
    );
    [dispose, it.dispose, places.dispose, loc.dispose].forEach(addTearDown);
  }
  final places = MapPlaceOverlayController();
  final FakeDirectionsClient dirs;
  late final TransitModeController c;
  late final ScriptedModelClient model;
  var _disposed = false;
  MapRouteOverlay? get ov => c.routeOverlay.value;
  bool get unavail => c.routePreviewUnavailable.value;
  void sel(TransitJourney j, TransitRouteMode m, _P o, _P d) =>
      c.handleRouteSelected(
        TransitRouteSelection(journey: j, mode: m, origin: o, destination: d),
      );
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    c.dispose();
  }
}
