import 'dart:convert';

import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transitland_departures.dart';
import 'package:flutter_test/flutter_test.dart';

final DateTime _t0 = DateTime.utc(2026, 7, 5, 18, 20);
const _d = '2026-07-05T';

TransitlandStop _s(String k, String n, [double? lat, double? lng]) =>
    TransitlandStop(key: k, name: n, lat: lat, lng: lng);

Map<String, Object?> _dep({
  String? est,
  String? sched,
  String? loc,
  Map<String, Object?>? raw,
  String? head,
  String? sh,
  String? ln,
  String? id,
  int? type,
  String? col,
  String? ag,
  Map<String, Object?>? ex,
}) => {
  ...?ex,
  'trip': {
    'trip_headsign': ?head,
    'route': {
      'route_short_name': ?sh,
      'route_long_name': ?ln,
      'route_id': ?id,
      'route_type': ?type,
      'route_color': ?col,
      if (ag != null) 'agency': {'agency_name': ag},
    },
  },
  'departure':
      raw ??
      {'estimated_utc': ?est, 'scheduled_utc': ?sched, 'scheduled_local': ?loc},
};

TransitlandBoard _parse(List<Object?> deps, {String? stop, String? filter}) =>
    parseTransitlandDepartureBoard(
      {
        'stops': [
          {'stop_name': ?stop, 'departures': deps},
        ],
      },
      fetchedAt: _t0,
      lineFilter: filter,
    );

List<String> _k(Iterable<TransitlandStop> s) => [for (final x in s) x.key];

void main() {
  test('parseTransitlandStops keys, location_type, GeoJSON, invalid', () {
    final stops = parseTransitlandStops(
      jsonDecode('''
{"stops": [
  {"id": 1, "onestop_id": "s-embr", "stop_name": "Embarcadero"},
  {"id": 42, "stop_name": "Main St"}, {"stop_name": "No key"},
  {"id": 7, "stop_name": "Has key", "location_type": 0},
  {"onestop_id": "st", "stop_name": "St", "location_type": 1},
  {"onestop_id": "en", "stop_name": "En", "location_type": 2},
  {"onestop_id": "nd", "stop_name": "Nd", "location_type": 3},
  {"onestop_id": "geo", "stop_name": "Geo",
   "geometry": {"type": "Point", "coordinates": [-0.1278, 51.5074]}}
]}'''),
    );
    expect(stops.map((s) => s.key), ['s-embr', '42', '7', 'st', 'geo']);
    expect(stops.map((s) => s.name), [
      'Embarcadero',
      'Main St',
      'Has key',
      'St',
      'Geo',
    ]);
    expect((stops.last.lat, stops.last.lng), (51.5074, -0.1278));
    for (final bad in [
      null,
      'not a map',
      {'stops': 'nope'},
    ]) {
      expect(parseTransitlandStops(bad), isEmpty);
    }
  });

  test('selectTransitlandStops and groups match, sort, cap, unnamed', () {
    final stops = [
      _s('1', 'Embarcadero'),
      _s('2', 'Embarcadero'),
      _s('3', 'Powell St'),
      _s('4', 'Civic Center'),
    ];
    List<String> sel(
      List<TransitlandStop> xs, {
      String? n,
      bool r = false,
      int m = 3,
    }) => _k(
      selectTransitlandStops(xs, stopName: n, requireNameMatch: r, maxStops: m),
    );

    expect(sel(const []), isEmpty);
    expect(sel(stops), ['1', '2']);
    expect(sel([_s('5', 'Powell St Station'), ...stops], n: 'Powell St'), [
      '3',
    ]);
    expect(sel(stops, n: 'Powell Street Station'), ['3']);
    expect(sel(stops, n: 'powell-st!!'), ['3']);
    expect(sel(stops, n: 'None', r: true), isEmpty);
    expect(sel(stops, n: 'None'), ['1', '2']);
    expect(sel(stops, n: 'embarcadero'), ['1', '2']);
    final many = [
      for (final k in ['a', 'b', 'c', 'd']) _s(k, 'C'),
    ];
    expect(sel(many, n: 'C', m: 2), ['a', 'b']);

    final geo = [
      _s('far', 'Far', 51.52, -0.14),
      _s('na', 'Close', 51.508, -0.128),
      _s('nb', 'Close', 51.5081, -0.1281),
      _s('mid', 'Mid', 51.512, -0.13),
      _s('ng', 'NoGeo'),
    ];
    final ord = selectTransitlandStopGroups(
      geo,
      nearLat: 51.5074,
      nearLng: -0.1278,
      maxGroups: 5,
    );
    expect(ord.map((g) => g.first.name), ['Close', 'Mid', 'Far', 'NoGeo']);
    expect(_k(ord.first), ['na', 'nb']);

    final six = [for (var i = 0; i < 6; i++) _s('s-$i', 'Stop $i')];
    expect(selectTransitlandStopGroups(six, maxGroups: 2), hasLength(2));

    final union = [
      _s('sf', 'Union Sq', 37.788, -122.4075),
      _s('nyc', 'Union Sq', 40.7359, -73.9904),
      _s('ng', 'Union Sq'),
    ];
    List<List<TransitlandStop>> near(List<TransitlandStop> xs) =>
        selectTransitlandStopGroups(
          xs,
          stopName: 'Union Sq',
          nearLat: 37.7885,
          nearLng: -122.4,
          maxDistanceMeters: 25000,
        );
    expect(near(union).single.single.key, 'sf');
    expect(near([union[1]]), isEmpty);

    final unnamed = [_s('u1', ''), _s('u2', '---')];
    expect(sel(unnamed, n: 'Powell', r: true), isEmpty);
    expect(selectTransitlandStopGroups(unnamed).map(_k), [
      ['u1'],
      ['u2'],
    ]);
  });

  test('transitlandLineIdFor maps GTFS and extended route types', () {
    expect(transitlandLineIdFor(null), regionalTransitLineId);
    final cases = [
      (regionalBusLineId, '3,11,200,250,299,700,800,899'),
      (regionalFerryLineId, '4,1000,1050,1099,1200,1250,1299'),
      (
        regionalRailLineId,
        '0,1,2,5,6,7,12,100,150,199,300,400,499,900,950,999,1300,1400,1499',
      ),
      (regionalTransitLineId, '8,9,10,13,500,600,1500'),
    ];
    for (final (want, csv) in cases) {
      for (final t in csv.split(',').map(int.parse)) {
        expect(transitlandLineIdFor(t), want, reason: '$t');
      }
    }
  });

  test('parseTransitlandDepartureBoard times, zoneless, stale, clamp', () {
    final b = _parse([
      _dep(
        head: 'Est',
        sh: 'N',
        ln: 'N Judah',
        type: 0,
        ag: 'Muni',
        est: '${_d}18:30:00Z',
      ),
      _dep(
        head: 'Sched',
        sh: 'N',
        type: 0,
        ag: 'Muni',
        sched: '${_d}18:30:00Z',
      ),
      _dep(ln: 'Blue', loc: '${_d}19:30:00+01:00'),
    ], stop: 'Embarcadero');
    expect((b.stationName, b.agencyName), ('Embarcadero', 'Muni'));
    final [e, s, l] = b.departures;
    expect(
      (e.live, e.serviceTimeKind, e.timeStatusLabel),
      (true, 'EstimatedUtc', 'Expected'),
    );
    expect(
      (e.minutes, e.serviceTime),
      (10, DateTime.utc(2026, 7, 5, 18, 30).toLocal()),
    );
    expect(
      (s.live, s.serviceTimeKind, s.timeStatusLabel),
      (false, 'ScheduledUtc', 'Scheduled'),
    );
    expect(
      (s.minutes, l.live, l.serviceTimeKind, l.minutes),
      (10, false, 'ScheduledUtc', 10),
    );

    final f = _parse([
      _dep(
        ln: 'Z',
        ex: {'service_date': '2026-07-05', 'departure_time': '18:30:00'},
        raw: {'scheduled': '18:30:00'},
      ),
      _dep(ln: 'Offsetless', loc: '${_d}18:30:00'),
      _dep(ln: 'Too Late', est: '${_d}18:18:59Z'),
      _dep(ln: 'Just In Time', est: '${_d}18:19:05Z'),
      _dep(ln: 'Rounds Up', est: '${_d}18:20:44Z'),
      _dep(ln: 'Already Due', est: '${_d}18:20:00Z'),
    ]);
    final mins = f.departures.map((d) => (d.destination, d.minutes));
    expect(mins, [('Just In Time', 0), ('Rounds Up', 1), ('Already Due', 0)]);
  });

  test('parseTransitlandDepartureBoard filter, hex, fallbacks, multi', () {
    final rows = [
      _dep(sh: 'N', ln: 'N Judah', id: 'r-n-judah', est: '${_d}18:25:00Z'),
      _dep(
        sh: 'K',
        ln: 'K Ingleside',
        id: 'r-k-ingleside',
        est: '${_d}18:26:00Z',
      ),
    ];
    for (final (q, want) in [
      ('n', 'N'),
      ('K Ingleside', 'K'),
      ('r-n-judah', 'N'),
      ('none', null),
    ]) {
      expect(_parse(rows, filter: q).departures.singleOrNull?.lineLabel, want);
    }
    for (final (col, want) in [
      ('1a2b3c', '1A2B3C'),
      ('#1a2b3c', '1A2B3C'),
      ('1a2b3', null),
      ('zzzzzz', null),
      (null, null),
    ]) {
      final d = _parse([
        _dep(ln: 'L', col: col, est: '${_d}18:25:00Z'),
      ]).departures.single;
      expect(d.lineColorHex, want);
    }
    final fb = _parse([
      _dep(head: 'Head', sh: 'N', ln: 'N Judah', est: '${_d}18:25:00Z'),
      _dep(ln: 'Long Only', est: '${_d}18:26:00Z'),
      _dep(est: '${_d}18:27:00Z'),
    ]);
    final got = fb.departures.map(
      (d) => (d.destination, d.lineLabel, d.operatorName),
    );
    expect(got, [
      ('Head', 'N', null),
      ('Long Only', 'Long Only', null),
      ('Transit', null, null),
    ]);
    expect(fb.agencyName, isNull);

    final multi = parseTransitlandDepartureBoard({
      'stops': [
        {
          'stop_name': '',
          'departures': [_dep(ln: 'A', ag: '', est: '${_d}18:25:00Z')],
        },
        {
          'stop_name': 'Second',
          'departures': [_dep(ln: 'B', ag: 'Ag B', est: '${_d}18:25:00Z')],
        },
      ],
    }, fetchedAt: _t0);
    expect((multi.stationName, multi.agencyName), ('Second', 'Ag B'));
    final empty = parseTransitlandDepartureBoard(null, fetchedAt: _t0);
    expect(
      (empty.departures.isEmpty, empty.stationName, empty.agencyName),
      (true, null, null),
    );
  });
}
