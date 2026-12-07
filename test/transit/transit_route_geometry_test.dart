import 'dart:convert';

import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const db = 'Downtown Berkeley';
  const emb = 'Embarcadero';
  const fb = 'Ferry Building';
  void eq(Object? a, Object? b) => expect(a, b);

  test('resolveTransitRouteStop handles names, abbrs, hints, unknown', () {
    eq(
      resolveTransitRouteStop('downtown berkeley')?.id,
      'bart-downtown-berkeley',
    );
    eq(resolveTransitRouteStop('DBRK')?.name, db);
    eq(resolveTransitRouteStop('Powell', lineId: 'muni-n')?.id, 'muni-powell');
    eq(
      resolveTransitRouteStop('Powell', lineId: 'bart-red')?.id,
      'bart-powell',
    );
    eq(resolveTransitRouteStop('Atlantis Terminal'), null);
  });

  test('direct, OAK connector, transfer, and current-location legs', () {
    final sfo = _ov(db, 'SFO', [_r('bart-red', db, 'SFO', 58, 18)])!;
    eq([sfo.segments.length, sfo.segments.single.points.length > 2], [1, true]);
    expect(_labels(sfo), contains('SFO'));

    final oak = _ov('Coliseum', 'Oakland Airport', [
      _r('bart-beige', 'Coliseum', 'Oakland Airport', 9, 1),
    ])!;
    eq(oak.segments.single.points.length, 2);
    expect(_labels(oak), contains('Oakland Airport'));

    final xfer = _ov('Walnut Creek', 'Berryessa/North San Jose', [
      _r('bart-yellow', 'Walnut Creek', 'MacArthur', 18, 4),
      _c('MacArthur', 4),
      _r('bart-orange', 'MacArthur', 'Berryessa/North San Jose', 54, 16),
    ], chg: 1)!;
    eq(xfer.segments.length, 2);
    expect(_transfers(xfer), contains('MacArthur'));

    const c1 = LocationCoordinate(latitude: 37.7858, longitude: -122.4064);
    final wr = _ov('Current location', 'SFO', [
      _w('Powell St', 4),
      _r('bart-yellow', 'Powell St', 'SFO', 34, 9),
    ], cur: c1)!;
    eq([wr.segments.first.dashed, wr.segments.first.points.first], [true, c1]);
    expect(_labels(wr), contains('Current location'));

    const c2 = LocationCoordinate(latitude: 37.792, longitude: -122.397);
    final foot = _ov('Current location', fb, [_w(fb, 8)], cur: c2)!;
    eq(
      [
        foot.segments.length,
        foot.segments.single.dashed,
        foot.segments.single.points.first,
      ],
      [1, true, c2],
    );
    expect(_labels(foot), containsAll(['Current location', fb]));
  });

  test('regional bus, trailing walk, mixed/Petaluma, and unresolved', () {
    final bus = _ov(db, 'MacArthur', [
      _r(regionalBusLineId, db, 'MacArthur', 18, 8),
    ])!;
    final s = bus.segments.single;
    eq(
      [bus.segments.length, s.label, s.color, s.dashed, s.points.length],
      [1, 'Bus', lineFor(regionalBusLineId).color, false, 2],
    );

    final ucb = _ov(db, 'UC Berkeley', [
      _r(regionalBusLineId, db, 'UC Berkeley', 7, 3),
    ])!;
    final end = ucb.segments.single.points.last;
    expect(end.latitude, closeTo(37.8719, 1e-4));
    expect(end.longitude, closeTo(-122.2585, 1e-4));
    expect(_labels(ucb), contains('UC Berkeley'));

    final walk = _ov('MacArthur', 'UC Berkeley', [
      _r('bart-red', 'MacArthur', db, 8, 2),
      _w('UC Berkeley', 9),
    ])!;
    eq(
      [
        walk.segments.length,
        walk.segments.last.label,
        walk.segments.last.dashed,
      ],
      [2, 'Walk', true],
    );
    expect(walk.segments.last.points.last.latitude, closeTo(37.8719, 1e-4));

    final mixed = _ov(db, fb, [
      _r('bart-red', db, emb, 27, 8),
      _c(emb, 4),
      _r(regionalBusLineId, emb, 'Salesforce Transit Center', 5, 1),
      _w(fb, 7),
    ], chg: 1)!;
    eq(_segLabels(mixed), ['Red Line', 'Bus', 'Walk']);
    eq(mixed.segments.last.dashed, true);
    expect(_transfers(mixed), contains(emb));

    final pet = _ov('Berkeley (BART)', 'Petaluma', [
      _r('bart-red', 'Berkeley (BART)', emb, 22, 10),
      _w(fb, 5),
      _r(regionalBusLineId, fb, 'Petaluma', 45),
    ], chg: 1)!;
    eq(_segLabels(pet), ['Red Line', 'Walk', 'Bus']);
    expect(pet.segments.last.points.last.latitude, closeTo(38.2324, 1e-4));
    expect(_labels(pet), contains('Petaluma'));

    final partial = _ov(db, fb, [
      _r('bart-red', db, emb, 27, 8),
      _r(regionalBusLineId, emb, 'Atlantis Terminal', 11),
      _w('Moon Base', 6),
      _w(fb, 7),
    ])!;
    eq(_segLabels(partial), ['Red Line', 'Walk']);
    expect(
      partial.segments.last.points.first.latitude,
      closeTo(37.792874, 1e-4),
    );
    eq(
      _ov('Atlantis Terminal', 'Moon Base', [
        _r('regional-transit', 'Atlantis Terminal', 'Moon Base', 42),
      ]),
      null,
    );

    // Regression checks for train line sequences & station fixes.
    expect(lineStopSequences['bart-blue'], contains('bart-bay-fair'));
    expect(lineStopSequences['bart-yellow'], contains('bart-pittsburg-center'));
    expect(
      bayAreaTransitStopsById['bart-12th-st-oakland']!.lineIds,
      isNot(contains('bart-green')),
    );
    expect(
      lineStopSequences['muni-t'],
      containsAll(['muni-chinatown-rose-pak', 'muni-union-square-market-st']),
    );
    expect(
      lineStopSequences['muni-t'],
      isNot(contains('muni-embarcadero')),
    );
    expect(
      lineStopSequences['caltrain'],
      containsAll([
        'caltrain-hayward-park',
        'caltrain-san-antonio',
        'caltrain-tamien',
      ]),
    );
    expect(resolveTransitRouteStop('SF Airport')?.id, 'bart-sfo');
    expect(resolveTransitRouteStop('SF Caltrain')?.id, 'sf-caltrain');
  });
}

Iterable<String> _labels(MapRouteOverlay ov) => ov.markers.map((m) => m.label);
Iterable<String?> _segLabels(MapRouteOverlay ov) =>
    ov.segments.map((s) => s.label);
Iterable<String> _transfers(MapRouteOverlay ov) =>
    ov.markers.where((m) => m.kind == .transfer).map((m) => m.label);

String _r(String l, String f, String t, int m, [int? s]) =>
    '{"type":"ride", "line":"$l", "from":"$f", "to":"$t", "mins":$m'
    '${s == null ? '' : ', "stops":$s'}}';
String _w(String to, int m) => '{"type":"walk", "to":"$to", "mins":$m}';
String _c(String st, int m) => '{"type":"change", "station":"$st", "mins":$m}';

MapRouteOverlay? _ov(
  String f,
  String t,
  List<String> legs, {
  LocationCoordinate? cur,
  int chg = 0,
}) => buildTransitJourneyRouteOverlay(
  TransitJourney.fromJson(
    jsonDecode(
          '{"recommended":true, "from":"$f", "to":"$t", "depart":"9:05", '
          '"arrive":"10:03", "duration":58, "changes":$chg, '
          '"legs":[${legs.join(',')}]}',
        )
        as Map<String, Object?>,
  ),
  currentLocation: cur,
);
