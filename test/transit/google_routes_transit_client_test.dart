import 'dart:convert';

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_common.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

typedef _J = GoogleRoutesTransitJourney;
typedef _L = GoogleRoutesTransitLeg;
typedef _C = GoogleRoutesTransitClient;

const _orig = LocationCoordinate(latitude: 37.87, longitude: -122.27);
const _dest = LocationCoordinate(latitude: 37.795, longitude: -122.393);

http.Response _json(Map<String, Object?> b, [int s = 200]) =>
    http.Response(jsonEncode(b), s);

Map<String, Object?> _resp(
  List<Map<String, Object?>> steps, {
  String? dur,
  Map<String, Object?>? fare,
}) => {
  'routes': [
    {
      'legs': [
        {'steps': steps},
      ],
      'duration': ?dur,
      if (fare != null) 'travelAdvisory': {'transitFare': fare},
    },
  ],
};

Map<String, Object?> _walk(String d) => {'travelMode': 'WALK', 'duration': d};

Map<String, Object?> _ride(
  String spec, {
  String dur = '600s',
  String? sh,
  String? veh,
  String? col,
  int? stops,
}) {
  final [ag, line, from, to, span] = spec.split('|');
  final [dep, arr] = span.split('-');
  return {
    'travelMode': 'TRANSIT',
    'duration': dur,
    'transitDetails': {
      'stopCount': ?stops,
      'stopDetails': {
        'departureStop': {'name': from},
        'arrivalStop': {'name': to},
        'departureTime': '2026-06-27T$dep-07:00',
        'arrivalTime': '2026-06-27T$arr-07:00',
      },
      'transitLine': {
        'agencies': [
          {'name': ag},
        ],
        'name': line,
        'nameShort': ?sh,
        if (veh != null) 'vehicle': {'type': veh},
        'color': ?col,
      },
    },
  };
}

_C _client(Map<String, Object?> r, [int s = 200]) =>
    _C(apiKey: 'routes-key', httpClient: MockClient((_) async => _json(r, s)));

Future<_J> _steps(
  List<Map<String, Object?>> steps, {
  String dest = 'Destination',
  Map<String, Object?>? fare,
}) => _client(
  _resp(steps, fare: fare),
).fetchBestRoute(origin: _orig, destination: _dest, destinationName: dest);

typedef _Ex = GoogleRoutesTransitException;
Matcher _err(String s) =>
    throwsA(isA<_Ex>().having((e) => e.message, 'msg', contains(s)));

void main() {
  test('formatFareAmount and googleRoutesApiKey handle all cases', () {
    for (final (amt, code, want) in [
      (6.5, 'USD', r'$6.50'),
      (1.75, 'GBP', '£1.75'),
      (3.2, 'EUR', '€3.20'),
      (2.8, 'BRL', r'R$2.80'),
      (210.0, 'JPY', '¥210'),
      (1500.0, 'KRW', '₩1500'),
      (2.4, 'PLN', '2.40 PLN'),
      (12.0, 'sek', '12.00 SEK'),
      (4.2, '  ', r'$4.20'),
    ]) {
      expect(formatFareAmount(amt, currencyCode: code), want);
    }
    expect(formatFareAmount(4.2), r'$4.20');
    expect(googleRoutesApiKey(routesKey: 'r', mapsKey: 'm'), 'r');
    expect(googleRoutesApiKey(mapsKey: 'm'), 'm');
    expect(googleRoutesApiKey(explicit: ' e ', routesKey: 'r'), 'e');
    expect(googleRoutesApiKey(explicit: '  ', routesKey: 'r'), 'r');
    expect(googleRoutesApiKey(), isEmpty);
  });

  test('field mask and POST request/response for BART, fare, walk', () async {
    const mask = _C.defaultFieldMask;
    expect(mask, isNot(contains('routes.legs.steps.duration')));
    expect(mask, contains('routes.legs.steps.staticDuration'));
    expect(mask, contains('routes.legs.steps.transitDetails'));
    expect(mask, isNot(contains('navigationInstruction')));

    late http.Request sent;
    final bart = _ride(
      'BART|BART Red Line|DBRK|Embarcadero|08:05:00-08:30:00',
      dur: '1500s',
      sh: 'Red',
      stops: 9,
      col: '#ED1C24',
    );
    final resp = _resp(
      [_walk('300s'), bart, _walk('300s')],
      dur: '1800s',
      fare: {'currencyCode': 'USD', 'units': '6', 'nanos': 500000000},
    );
    final c = _C(
      apiKey: 'routes-key',
      baseUrl: 'https://routes.test',
      httpClient: MockClient((r) async {
        sent = r;
        return _json(resp);
      }),
    );
    final j = await c.fetchBestRoute(
      origin: _orig,
      destination: _dest,
      departureTime: DateTime.parse('2026-06-27T15:00:00Z'),
      originName: 'Home',
      destinationName: 'Ferry Building',
      routingPreference: TransitRoutingPreference.fewerTransfers,
    );

    expect(sent.method, 'POST');
    expect('${sent.url}', 'https://routes.test/directions/v2:computeRoutes');
    expect(sent.headers['X-Goog-Api-Key'], 'routes-key');
    expect(sent.headers['X-Goog-FieldMask'], mask);
    final body = jsonDecode(sent.body) as Map<String, Object?>;
    expect(
      (body['travelMode'], body['departureTime']),
      ('TRANSIT', '2026-06-27T15:00:00.000Z'),
    );
    expect(body['transitPreferences'], {
      'routingPreference': 'FEWER_TRANSFERS',
    });
    final wantOrig = jsonDecode(
      '{"location": {"latLng": {"latitude": 37.87, "longitude": -122.27}}}',
    );
    expect(body['origin'], wantOrig);

    expect((j.from, j.to), ('Home', 'Ferry Building'));
    expect((j.departClock, j.arriveClock), ('8:00', '8:35'));
    expect((j.durationMinutes, j.changes, j.fare), (30, 0, r'$6.50'));
    expect(j.legs.map((l) => l.lineId), ['', 'bart-red', '']);
    final b = j.legs[1];
    expect((b.stopCount, b.lineColor, b.lineLabel), (9, '', ''));
    expect(b.operatorName, '');
    expect(b.toTransitJourneyJson(), isNot(contains('lineColor')));
    final wj = j.toTransitJourneyJson();
    expect(wj['fare'], r'$6.50');
    expect(wj['legs'], contains(containsPair('line', 'bart-red')));
  });

  test('serializes TransitJourney JSON with caller metadata', () {
    const j = _J(
      from: 'Coffee',
      to: 'Museum',
      departClock: '10:30',
      arriveClock: '10:52',
      durationMinutes: 22,
      changes: 1,
      fare: r'$2.75',
      legs: [
        _L.ride(
          durationMinutes: 10,
          lineId: 'regional-bus',
          from: 'Coffee',
          to: 'Transfer',
          stopCount: 4,
        ),
        _L.change(durationMinutes: 4, station: 'Transfer'),
        _L.ride(
          durationMinutes: 8,
          lineId: 'muni-n',
          from: 'Transfer',
          to: 'Museum',
        ),
      ],
    );
    final want = jsonDecode(r'''
{"recommended": false, "tag": "Seg 2", "from": "Coffee", "to": "Museum",
 "depart": "10:30", "arrive": "10:52", "duration": 22, "changes": 1,
 "fare": "$2.75", "crowd": "Some seats", "legs": [
  {"type": "ride", "line": "regional-bus", "from": "Coffee",
   "to": "Transfer", "mins": 10, "stops": 4},
  {"type": "change", "station": "Transfer", "mins": 4},
  {"type": "ride", "line": "muni-n", "from": "Transfer",
   "to": "Museum", "mins": 8}]}''');
    expect(j.toTransitJourneyJson(recommended: false, tag: 'Seg 2'), want);
  });

  test('collapses walks and computes Caltrain/Muni transfer waits', () async {
    final bart = _ride(
      'BART|BART Red Line|DBRK|Embarcadero|08:05:00-08:30:00',
      dur: '1500s',
      sh: 'Red',
    );
    final w = await _steps(
      [
        for (final d in ['130s', '95s', '75s']) _walk(d),
        bart,
        _walk('70s'),
        _walk('40s'),
      ],
      dest: 'Ferry Building',
    );
    expect(w.legs.map((l) => l.type), ['walk', 'ride', 'walk']);
    expect(w.legs.map((l) => l.durationMinutes), [5, 25, 2]);
    expect((w.legs.first.to, w.legs.last.to), ('DBRK', 'Ferry Building'));
    expect((w.departClock, w.arriveClock), ('8:00', '8:32'));

    final ct = _ride(
      'Caltrain|Caltrain Local|22nd St|4th & King|09:00:00-09:20:00',
      dur: '1200s',
    );
    final muni = _ride(
      'SFMTA|N Judah|4th & King|Embarcadero|09:26:00-09:34:00',
      dur: '480s',
      sh: 'N',
      veh: 'TRAM',
    );
    final xfer = await _steps([ct, _walk('240s'), muni]);
    expect(
      (xfer.changes, xfer.legs[1].to, xfer.legs[2].station),
      (1, '4th & King', '4th & King'),
    );
    expect(xfer.legs.map((l) => l.type), ['ride', 'walk', 'change', 'ride']);
    expect(xfer.legs.map((l) => l.lineId), ['caltrain', '', '', 'muni-n']);
    expect(xfer.legs.map((l) => l.durationMinutes), [20, 4, 2, 8]);
    expect(xfer.toPromptFacts(), contains('1 change'));

    final adj = await _steps([ct, muni]);
    expect(
      (adj.durationMinutes, adj.changes, adj.legs[1].station),
      (34, 1, '4th & King'),
    );
    expect(adj.legs.map((l) => l.type), ['ride', 'change', 'ride']);
    expect(adj.legs.map((l) => l.lineId), ['caltrain', '', 'muni-n']);
    expect(adj.legs.map((l) => l.durationMinutes), [20, 6, 8]);
  });

  test('regional fallbacks, foreign style, min clamps, and errors', () async {
    final bay = await _steps([
      _ride('AC Transit|72M|A|B|10:00:00-10:10:00', veh: 'BUS'),
      _ride('Some Shuttle|Connector|B|C|10:12:00-10:22:00'),
    ]);
    expect(bay.legs.first.lineId, regionalBusLineId);
    expect(bay.legs.last.lineId, regionalTransitLineId);

    final gbp = {'currencyCode': 'GBP', 'units': '1', 'nanos': 750000000};
    final tfl = await _steps([
      _ride(
        'TfL|Victoria line|Oxford|Victoria|09:00:00-09:15:00',
        dur: '900s',
        sh: 'Victoria',
        veh: 'HEAVY_RAIL',
        col: '#0019A8',
      ),
    ], fare: gbp);
    final l = tfl.legs.single;
    expect(tfl.fare, '£1.75');
    expect(
      (l.lineId, l.lineColor, l.lineLabel),
      ('regional-rail', '0019A8', 'Victoria'),
    );
    expect(
      (l.operatorName, l.toTransitJourneyJson()['operatorName']),
      ('TfL', 'TfL'),
    );

    final same = await _steps([
      _ride(
        'BART|BART Red Line|DBRK|NBRK|09:00:00-09:00:00',
        dur: '90s',
        sh: 'Red',
      ),
    ]);
    expect((same.durationMinutes, same.arriveClock), (2, '9:02'));
    expect(same.legs.single.durationMinutes, 2);

    final sub30 = await _steps([
      _walk('20s'),
      _ride('BART|BART Red Line|A|B|09:00:00-09:00:20', dur: '20s', sh: 'Red'),
    ]);
    expect(sub30.legs.map((x) => x.durationMinutes), [1, 1]);

    Future<_J> go(_C c) => c.fetchBestRoute(origin: _orig, destination: _dest);
    final noKey = _C(apiKey: ' ', httpClient: unexpectedHttpClient('Routes'));
    await expectLater(go(noKey), _err('GOOGLE_MAPS_API_KEY'));
    await expectLater(
      go(_client({'routes': <Object?>[]})),
      _err('did not return'),
    );
    final badKey = _client({
      'error': {'message': 'API key not valid'},
    }, 403);
    await expectLater(go(badKey), _err('API key not valid'));
  });
}
