import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

typedef _St = SavedItineraryTransitPlanStatus;
typedef _M = DirectionsTravelMode;
typedef _Ex = GoogleRoutesTransitException;
typedef _J = GoogleRoutesTransitJourney;
typedef _L = GoogleRoutesTransitLeg;

const _sf = LocationCoordinate(latitude: 37.78, longitude: -122.41);
const _sf2 = LocationCoordinate(latitude: 37.785, longitude: -122.401);
final DateTime _t10z = DateTime.parse('2026-06-27T10:00:00Z');
final DateTime _t10 = DateTime.parse('2026-06-27T10:00:00');
const _noRoute = _Ex('No route');

ItineraryStop _s(String id, String t, [double? lat, double? lng, int d = 60]) =>
    ItineraryStop(
      localId: id,
      title: t,
      durationMinutes: d,
      latitude: lat,
      longitude: lng,
    );

List<ItineraryStop> _sfStops([int d = 60]) => [
  _s('s1', 'Coffee', 37.776, -122.408, d),
  _s('s2', 'Museum', 37.785, -122.401),
  _s('s3', 'Dinner', 37.789, -122.39),
];

FakeDirectionsClient _dirs({(int, int)? w, (int, int)? d}) =>
    FakeDirectionsClient(
      onFetch: (_, _, m) async {
        final p = m == _M.walk ? w : d;
        if (p == null) throw const GoogleDirectionsException('not scripted');
        return DirectionsRoute(
          mode: m,
          durationMinutes: p.$1,
          distanceMeters: p.$2,
          overviewPoints: const [_sf, _sf2],
        );
      },
    );

({FakeTransitRouteClient c, List<(String, String, DateTime)> reqs}) _tr({
  Object? err,
  int dur = 10,
  String fare = '',
  List<Object> out = const [],
  String line = 'regional-transit',
  String col = '',
  String lbl = '',
  String op = '',
}) {
  final reqs = <(String, String, DateTime)>[];
  String clk(DateTime v) => '${v.hour}:${v.minute.toString().padLeft(2, '0')}';
  final c = FakeTransitRouteClient(
    onFetch: (_, _, dep, from, to) async {
      final d = dep ?? _t10z;
      final i = reqs.length;
      reqs.add((from, to, d));
      final e = err ?? (i < out.length && out[i] is! int ? out[i] : null);
      if (e is Exception) throw e;
      if (e is Error) throw e;
      final m = i < out.length && out[i] is int ? out[i] as int : dur;
      final a = d.add(Duration(minutes: m));
      return _J(
        from: from,
        to: to,
        departClock: clk(d),
        arriveClock: clk(a),
        durationMinutes: m,
        changes: 0,
        fare: fare,
        departureDateTime: d,
        arrivalDateTime: a,
        legs: [
          _L.ride(
            durationMinutes: m,
            lineId: line,
            from: from,
            to: to,
            lineColor: col,
            lineLabel: lbl,
            operatorName: op,
          ),
        ],
      );
    },
  );
  return (c: c, reqs: reqs);
}

Future<SavedItineraryTransitPlan> _plan(
  List<ItineraryStop> stops,
  TransitRouteClient c, {
  DirectionsClient? dirs,
  LocationCoordinate? loc,
  DateTime? dep,
}) => SavedItineraryTransitPlanner(
  client: c,
  directionsClient: dirs ?? _dirs(),
).plan(stops: stops, currentLocation: loc, departureTime: dep ?? _t10z);

Map<String, Object?> _firstSeg(SavedItineraryTransitPlan p) =>
    (p.toStructuredJson()['segments']! as List).single as Map<String, Object?>;

void main() {
  test('transitRouteRequestFor builds ordered request and null for empty', () {
    final q = transitRouteRequestFor([_s('1', 'Coffee'), _s('2', 'Museum')])!;
    expect(q, contains('Route this saved itinerary in order'));
    expect(q, contains('Coffee'));
    expect(q, contains('Museum'));
    expect(q, contains('eligible Google Maps POI markers'));
    expect(transitRouteRequestFor(const []), isNull);
  });

  test('plans one stop from current location and serializes cards', () async {
    final t1 = _tr();
    final d1 = _dirs();
    final p1 = await _plan(
      [_s('1', 'Ferry Building', 37.795, -122.393)],
      t1.c,
      dirs: d1,
      loc: _sf,
      dep: DateTime.parse('2026-06-27T15:00:00Z'),
    );
    final s1 = p1.segments.single;
    expect((p1.status, s1.fromName), (_St.available, 'Current location'));
    expect(s1.toName, 'Ferry Building');
    expect(t1.reqs.single.$3.toIso8601String(), contains('15:00:00'));
    expect(
      p1.toPromptContext(),
      contains('Current location to Ferry Building'),
    );
    expect(d1.requestedModes, isEmpty);

    final t2 = _tr(fare: r'$2.75', out: [10, _noRoute]);
    final d2 = _dirs();
    final p2 = await _plan(_sfStops(20), t2.c, dirs: d2, loc: _sf, dep: _t10);
    expect(p2.status, _St.partial);
    expect(p2.notes.single, contains('earliest estimates'));
    expect(d2.requestedModes, [_M.walk, _M.drive]);
    final want = jsonDecode(r'''
{"component": "TransitItinerary", "segments": [
 {"index": 1, "status": "available", "from": "Current location",
  "to": "Coffee", "fromLat": 37.78, "fromLng": -122.41, "toLat": 37.776,
  "toLng": -122.408, "requestedDeparture": "2026-06-27 10:00",
  "journey": {"recommended": true, "from": "Current location", "to": "Coffee",
   "depart": "10:00", "arrive": "10:10", "duration": 10, "changes": 0,
   "fare": "$2.75", "crowd": "Some seats", "legs": [{"type": "ride",
    "line": "regional-transit", "from": "Current location",
    "to": "Coffee", "mins": 10}]}},
 {"index": 2, "status": "unavailable", "from": "Coffee", "to": "Museum",
  "fromLat": 37.776, "fromLng": -122.408, "toLat": 37.785, "toLng": -122.401,
  "requestedDeparture": "2026-06-27 10:30",
  "note": "No route. Do not fabricate times for this segment."},
 {"index": 3, "status": "available", "from": "Museum", "to": "Dinner",
  "fromLat": 37.785, "fromLng": -122.401, "toLat": 37.789, "toLng": -122.39,
  "requestedDeparture": "2026-06-27 11:30",
  "journey": {"recommended": false, "from": "Museum", "to": "Dinner",
   "depart": "11:30", "arrive": "11:40", "duration": 10, "changes": 0,
   "fare": "$2.75", "crowd": "Some seats", "legs": [{"type": "ride",
    "line": "regional-transit", "from": "Museum", "to": "Dinner",
    "mins": 10}]}}]}''');
    expect(p2.toStructuredJson(), want);
  });

  test(
    'dwell, missing/far origin, and missing-coord recovery',
    () async {
      final t1 = _tr();
      final p1 = await _plan(_sfStops(30), t1.c);
      expect(p1.status, _St.available);
      expect(p1.notes.single, contains('Current location is unavailable'));
      expect(t1.reqs, [
        ('Coffee', 'Museum', DateTime.parse('2026-06-27T10:30:00Z')),
        ('Museum', 'Dinner', DateTime.parse('2026-06-27T11:40:00Z')),
      ]);

      final t2 = _tr();
      final sp = [
        _s('1', 'Praca da Se', -23.5503, -46.6339),
        _s('2', 'Beco', -23.5588, -46.6889),
      ];
      final p2 = await _plan(sp, t2.c, loc: _sf);
      expect(p2.status, _St.available);
      expect(t2.reqs.map((r) => (r.$1, r.$2)), [('Praca da Se', 'Beco')]);
      expect(p2.notes.single, contains('starts at the first saved stop'));

      final t3 = _tr();
      final miss = [_s('1', 'Coffee'), _s('2', 'Museum', 37.785, -122.401)];
      final p3 = await _plan(miss, t3.c, loc: _sf);
      expect((t3.reqs.isEmpty, p3.status), (true, _St.unavailable));
      expect(
        (p3.segments.length, p3.segments.every((s) => !s.available)),
        (2, true),
      );
      expect(p3.toPromptContext(), contains('Missing coordinates for Coffee'));
      expect(p3.toPromptContext(), contains('do not fabricate'));

      final t4 = _tr();
      final p4 = await _plan(
        [
          _s('1', 'Coffee', 37.776, -122.408),
          _s('2', 'Museum'),
          _s('3', 'Dinner', 37.789, -122.39),
          _s('4', 'Theater', 37.792, -122.4),
        ],
        t4.c,
        loc: _sf,
      );
      expect((p4.status, p4.segments.length), (_St.partial, 4));
      expect(p4.segments.last.available, isTrue);
      expect(t4.reqs.map((r) => r.$1), ['Current location', 'Dinner']);
      final lastDep = p4.segments.last.requestedDepartureTime;
      expect(lastDep, DateTime.parse('2026-06-27T13:10:00Z'));
      expect(p4.notes.single, contains('earliest estimates'));
    },
  );

  test('planner, unexpected, zero-duration, and missing-key errors', () async {
    final two = _sfStops().take(2).toList();
    final api = await _plan(two, _tr(err: const _Ex('Google Routes failed')).c);
    expect(api.status, _St.unavailable);
    expect(api.segments.single.note, contains('Google Routes failed'));
    expect(api.segments.single.note, contains('Do not fabricate times'));

    final boom = await _plan(two, _tr(err: StateError('boom')).c);
    expect(boom.status, _St.unavailable);
    expect(boom.segments.single.note, contains('failed unexpectedly'));
    expect(boom.segments.single.note, contains('Do not fabricate times'));

    final zero = await _plan(two, _tr(dur: 0).c);
    expect((zero.status, zero.hasAvailableSegments), (_St.unavailable, false));
    expect(zero.segments.single.note, contains('no usable transit times'));
    expect(zero.toPromptContext(), contains('do not fabricate'));

    final noKeyDir = _dirs();
    final nk = _tr(err: const _Ex('GOOGLE_MAPS_API_KEY is required.')).c;
    final noKey = await _plan(two, nk, dirs: noKeyDir);
    expect(noKey.status, _St.unavailable);
    expect(noKey.segments.single.note, contains('GOOGLE_MAPS_API_KEY'));
    expect(noKeyDir.requestedModes, isEmpty);
  });

  test('walk/drive fallbacks, >3h cap, baseline advance, styling', () async {
    final two = _sfStops().take(2).toList();
    final altDirs = _dirs(w: (52, 4100), d: (14, 5600));
    final opts = await _plan(
      two,
      _tr(out: [_noRoute]).c,
      dirs: altDirs,
      dep: _t10,
    );
    expect((opts.status, opts.hasAvailableSegments), (_St.partial, false));
    expect(opts.hasRenderableSegments, isTrue);
    final wantAlt = jsonDecode(
      '''
{"index": 1, "status": "alternatives", "from": "Coffee", "to": "Museum",
 "fromLat": 37.776, "fromLng": -122.408, "toLat": 37.785, "toLng": -122.401,
 "requestedDeparture": "2026-06-27 11:00",
 "walk": {"mins": 52, "distanceMeters": 4100, "depart": "11:00", "arrive": "11:52"},
 "drive": {"mins": 14, "distanceMeters": 5600, "depart": "11:00", "arrive": "11:14"},
 "note": "No transit route was found for this hop; the walk and drive times are data-backed."}''',
    );
    expect(_firstSeg(opts), wantAlt);
    expect(opts.toPromptContext(), contains('walk 52 min'));
    expect(opts.toPromptContext(), contains('drive 14 min'));

    final lwDirs = _dirs(w: (200, 16000), d: (30, 24000));
    final lw = await _plan(
      two,
      _tr(out: [_noRoute]).c,
      dirs: lwDirs,
      dep: _t10,
    );
    final lSeg = _firstSeg(lw);
    expect((lSeg['status'], lSeg.containsKey('walk')), ('alternatives', false));
    expect((lSeg['drive']! as Map)['mins'], 30);

    final tc = _tr(out: [_noRoute, 10]);
    final ch = await _plan(_sfStops(), tc.c, dirs: altDirs);
    expect(ch.status, _St.partial);
    expect(tc.reqs.last.$3, DateTime.parse('2026-06-27T12:14:00Z'));
    expect(ch.notes.where((n) => n.contains('earliest estimates')), isEmpty);

    final all = await _plan(
      _sfStops(),
      _tr(err: _noRoute).c,
      dirs: _dirs(w: (8, 600), d: (4, 1200)),
    );
    expect((all.status, all.hasAvailableSegments), (_St.partial, false));
    expect(all.hasRenderableSegments, isTrue);
    expect(all.segments.every((s) => s.hasModeOptions), isTrue);

    final regC = _tr(
      dur: 12,
      line: 'regional-rail',
      col: '0019A8',
      lbl: 'Victoria',
      op: 'TfL',
    ).c;
    final reg = await _plan(
      [_s('1', 'Oxford Circus', 51.515, -0.141)],
      regC,
      loc: const LocationCoordinate(latitude: 51.531, longitude: -0.124),
    );
    final legJ =
        ((_firstSeg(reg)['journey']! as Map)['legs']! as List).single
            as Map<String, Object?>;
    final leg = TransitLeg.fromJson(legJ);
    expect(
      (legJ['lineColor'], legJ['lineLabel'], legJ['operatorName']),
      ('0019A8', 'Victoria', 'TfL'),
    );
    expect(
      (leg.lineColor, leg.lineLabel, leg.operatorName),
      ('0019A8', 'Victoria', 'TfL'),
    );
  });
}
