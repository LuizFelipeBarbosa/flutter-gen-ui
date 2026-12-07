import 'dart:async';
import 'dart:convert';

import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

typedef _Req = LiveDeparturesRequest;
typedef _Ex = LiveDeparturesException;

final DateTime _t5 = DateTime.parse('2026-06-26T12:00:00Z');
final DateTime _t5Half = DateTime.parse('2026-06-26T12:00:30Z');
final DateTime _tT = DateTime.parse('2026-07-05T18:20:00Z');
const _d5 = '2026-06-26T';
const _dT = '2026-07-05T';
const _tlStops = '/api/v2/rest/stops';

http.Response _ok(Object b, {bool bom = false}) {
  final s = b is String ? b : jsonEncode(b);
  return bom
      ? http.Response.bytes(utf8.encode('\uFEFF$s'), 200)
      : http.Response(s, 200);
}

http.Response _ops(List<(String, String, bool)> rows) => _ok({
  'operators': [
    for (final (id, n, m) in rows) {'Id': id, 'Name': n, 'Monitored': m},
  ],
});

http.Response _lines(List<(String, String, String)> rows) => _ok({
  'lines': [
    for (final (id, n, m) in rows) {'Id': id, 'Name': n, 'TransportMode': m},
  ],
});

http.Response _siri(List<Object?> visits, {bool bom = false}) => _ok({
  'ServiceDelivery': {
    'StopMonitoringDelivery': {'MonitoredStopVisit': visits},
  },
}, bom: bom);

Map<String, Object?> _v(
  String line,
  String dest, {
  String stop = 'Embarcadero Station',
  String? ed,
  String? ea,
  String? ad,
  String? aa,
}) => {
  'MonitoredVehicleJourney': {
    'LineRef': line,
    'PublishedLineName': line,
    'DestinationName': dest,
    'MonitoredCall': {
      'StopPointName': stop,
      'ExpectedDepartureTime': ?ed,
      'ExpectedArrivalTime': ?ea,
      'AimedDepartureTime': ?ad,
      'AimedArrivalTime': ?aa,
    },
  },
};

http.Response _siriStops(List<(String, String)> pts) => _ok({
  'Contents': {
    'dataObjects': {
      'id': 'SF',
      'ScheduledStopPoint': [
        for (final (id, n) in pts) {'id': id, 'Name': n},
      ],
    },
  },
});

Map<String, Object?> _st(String id, String n, [double? lat, double? lng]) => {
  'onestop_id': id,
  'stop_name': n,
  if (lat != null && lng != null)
    'geometry': {
      'type': 'Point',
      'coordinates': [lng, lat],
    },
};

http.Response _tl(List<Object?> stops) => _ok({'stops': stops});

Map<String, Object?> _dep({
  String? head,
  String? sh,
  String? ln,
  String? col,
  String ag = 'Agency',
  String? est,
  String? sched,
}) => {
  'trip': {
    'trip_headsign': ?head,
    'route': {
      'route_short_name': ?sh,
      'route_long_name': ?ln,
      'route_color': ?col,
      'agency': {'agency_name': ag},
    },
  },
  'departure': {'estimated_utc': ?est, 'scheduled_utc': ?sched},
};

http.Response _deps(String stop, List<Object?> deps) => _tl([
  {'stop_name': stop, 'departures': deps},
]);

http.Response _sample(String stop, [String est = '${_dT}18:30:00Z']) =>
    _deps(stop, [_dep(head: 'Uptown', sh: 'A', ag: 'City Transit', est: est)]);

Matcher _err(String s) =>
    throwsA(isA<_Ex>().having((e) => e.message, 'msg', contains(s)));

LiveDeparturesClient _client(
  Future<http.Response> Function(http.Request) fn, {
  DateTime Function()? now,
  Duration? soft,
}) => LiveDeparturesClient(
  key511: 'test-511-key',
  transitlandApiKey: 'test-tl-key',
  now: now ?? () => _tT,
  transitlandSoftDeadline: soft ?? const Duration(seconds: 7),
  httpClient: MockClient(fn),
);

void main() {
  test('511 requires KEY_511 and filters/caches monitored agencies', () async {
    final noKey = LiveDeparturesClient(httpClient: unexpectedHttpClient('511'));
    await expectLater(
      noKey.fetch511Departures(agency: 'SF', stopCode: '15184'),
      _err('KEY_511'),
    );

    var calls = 0;
    final c = _client((r) async {
      if (r.url.path != '/transit/operators') return http.Response('', 404);
      calls++;
      return _ops([
        ('SF', 'Muni', true),
        ('5E', 'Internal', true),
        ('ZZ', 'Static', false),
      ]);
    });
    final a = await c.monitoredAgencies();
    final b = await c.monitoredAgencies();
    expect((a.single.id, identical(a, b), calls), ('SF', true, 1));
  });

  test(
    '511 resolves names, BOM, SIRI times, precedence, stale skip',
    () async {
      final urls = <Uri>[];
      final c = _client((r) async {
        urls.add(r.url);
        return switch (r.url.path) {
          '/transit/operators' => _ops([('SF', 'Muni', true)]),
          '/transit/stops' => _ok({
            'stops': [
              {'StopCode': '15184', 'Name': 'Metro Embarcadero'},
            ],
          }),
          '/transit/lines' => _lines([
            ('N', 'N Judah', 'tram'),
            ('K', 'K Ingleside', 'tram'),
          ]),
          '/transit/StopMonitoring' => _siri([
            _v('N', 'Ocean Beach', ed: '${_d5}12:04:00Z'),
            _v('K', 'Balboa Park', ea: '${_d5}12:06:00Z'),
            _v('N', 'Caltrain', ad: '${_d5}12:08:00Z'),
          ], bom: true),
          _ => http.Response('', 404),
        };
      }, now: () => _t5);

      final b = await c.fetch511Departures(
        agencyName: 'Muni',
        stopName: 'Metro Embarcadero',
      );
      final f = b.departures.first;
      expect((b.station, b.sourceLabel), ('Embarcadero Station', 'Muni'));
      expect(b.departures.map((d) => d.minutes), [4, 6, 8]);
      expect(
        (f.line, f.lineLabel, f.operatorName, f.mode),
        ('muni-n', 'N Judah', 'Muni', 'tram'),
      );
      final sm = urls
          .singleWhere((u) => u.path == '/transit/StopMonitoring')
          .queryParameters;
      expect(
        (sm['agency'], sm['stopcode'], sm['api_key']),
        ('SF', '15184', 'test-511-key'),
      );

      final prec = _client((r) async {
        if (r.url.path != '/transit/StopMonitoring') {
          return http.Response('', 404);
        }
        return _siri([
          _v(
            'N',
            'ExpDep',
            ed: '${_d5}12:06:00Z',
            ea: '${_d5}12:01:00Z',
            ad: '${_d5}12:02:00Z',
            aa: '${_d5}12:03:00Z',
          ),
          _v(
            'K',
            'ExpArr',
            ea: '${_d5}05:02:00-07:00',
            ad: '${_d5}12:04:00Z',
          ),
          _v('M', 'AimDep', ad: '${_d5}12:08:00Z', aa: '${_d5}12:05:00Z'),
          _v('T', 'PastAim', aa: '${_d5}04:59:00-07:00'),
          _v('N', 'StaleFb', ed: '${_d5}11:57:00Z', ad: '${_d5}12:07:00Z'),
          _v('K', 'Near', ed: '${_d5}11:59:00Z', ad: '${_d5}12:04:00Z'),
          _v('M', 'StaleOnly', ed: '${_d5}11:55:00Z'),
        ]);
      }, now: () => _t5Half);
      final pb = await prec.fetch511Departures(
        agency: 'SF',
        stopCode: '15184',
      );
      expect(pb.fetchedAt, _t5Half);
      final by = {for (final d in pb.departures) d.destination: d};
      expect(by, isNot(contains('StaleOnly')));
      for (final (k, m, kind, lbl, iso) in [
        ('ExpDep', 6, 'ExpectedDepartureTime', 'Expected', '${_d5}12:06:00Z'),
        ('ExpArr', 2, 'ExpectedArrivalTime', 'Expected', '${_d5}12:02:00Z'),
        ('AimDep', 8, 'AimedDepartureTime', 'Scheduled', '${_d5}12:08:00Z'),
        ('PastAim', 0, 'AimedArrivalTime', 'Scheduled', '${_d5}11:59:00Z'),
        ('StaleFb', 7, 'AimedDepartureTime', 'Scheduled', '${_d5}12:07:00Z'),
        ('Near', 0, 'ExpectedDepartureTime', 'Expected', '${_d5}11:59:00Z'),
      ]) {
        final d = by[k]!;
        expect(
          (d.minutes, d.serviceTimeKind, d.timeStatusLabel),
          (m, kind, lbl),
        );
        expect(d.serviceTime!.isAtSameMomentAs(DateTime.parse(iso)), isTrue);
      }
    },
  );

  test('uses and filters local Muni stop aliases for 4th & King', () async {
    final codes = <String?>[];
    final c = _client((r) async {
      if (r.url.path == '/transit/stops') {
        fail('must use local aliases');
      }
      return switch (r.url.path) {
        '/transit/operators' => _ops([('SF', 'Muni', true)]),
        '/transit/lines' => _lines([
          ('N', 'N Judah', 'tram'),
          ('T', 'T Third', 'tram'),
          ('91', '91 Owl', 'bus'),
        ]),
        '/transit/StopMonitoring' => () {
          final sc = r.url.queryParameters['stopcode'];
          codes.add(sc);
          final ln = sc == '17166' || sc == '17397'
              ? 'T'
              : sc == '17405'
              ? '91'
              : 'N';
          return _siri([
            _v(ln, 'Inbound', stop: '4th & King', ed: '${_d5}12:05:00Z'),
          ]);
        }(),
        _ => http.Response('', 404),
      };
    }, now: () => _t5);

    final b = await c.fetch511Departures(
      agency: 'SF',
      stopName: '4th & King',
    );
    expect(codes.toSet(), {'15239', '15240', '17166', '17397', '17405'});
    expect((b.station, b.departures.length), ('4th & King', 5));
    expect(
      b.departures.map((d) => d.line).toSet(),
      containsAll({'muni-n', 'muni-t', regionalBusLineId}),
    );
    codes.clear();
    await c.fetch511Departures(
      agency: 'SF',
      stopName: '4th & King',
      lineFilter: 'T Third',
    );
    expect(codes, ['17166', '17397']);
  });

  test('non-core ops, SIRI error, TTL, envelopes, parallel stops', () async {
    var now = _t5;
    var smCalls = 0;
    final monitored = <String>[];
    final barrier = Completer<void>();
    final c = _client((r) async {
      return switch (r.url.path) {
        '/transit/operators' => _ops([
          ('VT', 'VTA', true),
          ('SF', 'Muni', true),
        ]),
        '/transit/lines' => _lines([('22', '22 Local', 'bus')]),
        '/transit/stops' =>
          r.url.queryParameters['operator_id'] == 'SF'
              ? _siriStops([
                  ('15419', 'Metro Van Ness Station'),
                  ('16996', 'Van Ness Station Outbound'),
                  ('16806', 'Van Ness Ave & Bay St'),
                  ('18092', 'Van Ness Ave & Bush St'),
                  for (var i = 0; i < 5; i++) ('$i', 'Metro Station $i'),
                ])
              : _ok({
                  'stops': [
                    {'StopCode': '15184', 'Name': 'Van Ness Station'},
                  ],
                }),
        '/transit/StopMonitoring' => () async {
          final sc = r.url.queryParameters['stopcode'] ?? '';
          if (sc == 'bad') {
            return _ok(
              '{"ServiceDelivery": {"StopMonitoringDelivery": '
              '{"ErrorCondition": {"Description": "Invalid stop code"}}}}',
            );
          }
          if (sc == '15419' || sc == '16996') {
            monitored.add(sc);
            if (monitored.length == 2) barrier.complete();
            await barrier.future;
            return _siri([
              _v('N', 'Ocean Beach', stop: 'Van Ness', ed: '${_d5}12:04:00Z'),
            ]);
          }
          smCalls++;
          return _siri([
            _v('22', 'Palo Alto', stop: 'Santa Clara', ed: '${_d5}12:05:00Z'),
          ]);
        }(),
        _ => http.Response('', 404),
      };
    }, now: () => now);

    final vta = await c.fetch511Departures(agency: 'VT', stopCode: '64723');
    final d = vta.departures.single;
    expect((vta.sourceLabel, d.line), ('VTA', regionalBusLineId));
    expect((d.lineLabel, d.operatorName), ('22 Local', 'VTA'));
    await c.fetch511Departures(agency: 'VT', stopCode: '64723');
    now = now.add(const Duration(seconds: 61));
    await c.fetch511Departures(agency: 'VT', stopCode: '64723');
    expect(smCalls, 2);
    final badStop = c.fetch511Departures(agency: 'SF', stopCode: 'bad');
    await expectLater(badStop, _err('Invalid stop code'));

    expect((await c.stopsForAgency('SF')).first.code, '15419');
    final vtStop = (await c.stopsForAgency('VT')).single;
    expect((vtStop.code, vtStop.name), ('15184', 'Van Ness Station'));

    final vn = await c.fetch511Departures(agency: 'SF', stopName: 'Van Ness');
    expect(monitored, unorderedEquals(['15419', '16996']));
    expect(vn.departures, hasLength(2));
    final ambig = c.fetch511Departures(agency: 'SF', stopName: 'Metro');
    await expectLater(ambig, _err('ambiguous'));
  });

  test(
    'Transitland API key, radius, sort, fallthrough',
    () async {
      final noKey = LiveDeparturesClient(
        httpClient: unexpectedHttpClient('TL'),
      );
      final noKeyRes = noKey.fetch(const _Req.global(stopName: 'C'));
      await expectLater(noKeyRes, _err('TRANSITLAND_API_KEY'));

      final urls = <Uri>[];
      final c = _client((r) async {
        urls.add(r.url);
        return switch (r.url.path) {
          _tlStops => _tl(
            r.url.queryParameters['lat'] == '51.507'
                ? [
                    _st('s-pier', 'Embankment Pier'),
                    _st('s-ch', 'Charing Cross'),
                  ]
                : [_st('s-1', 'Central Station')],
          ),
          '$_tlStops/s-1/departures' => _deps('Central Station', [
            _dep(
              head: 'Uptown',
              sh: 'A',
              col: '1a2b3c',
              ag: 'City Transit',
              est: '${_dT}18:30:00Z',
            ),
            _dep(
              head: 'Downtown',
              sh: 'B',
              ag: 'City Transit',
              est: '${_dT}18:25:00Z',
            ),
          ]),
          '$_tlStops/s-pier/departures' => _deps('Embankment Pier', const []),
          '$_tlStops/s-ch/departures' => _deps('Charing Cross', [
            _dep(
              head: 'Dartford',
              sh: 'SE',
              ag: 'National Rail',
              est: '${_dT}18:26:00Z',
            ),
          ]),
          _ => http.Response('', 404),
        };
      });

      final b = await c.fetch(
        const _Req.global(lat: 37.1, lng: -122.1, radiusMeters: 500),
      );
      final q = urls.singleWhere((u) => u.path == _tlStops).queryParameters;
      expect(
        (q['apikey'], q['lat'], q['lon'], q['radius']),
        ('test-tl-key', '37.1', '-122.1', '400'),
      );
      expect((b.station, b.sourceLabel), ('Central Station', 'City Transit'));
      expect(b.departures.map((d) => d.minutes), [5, 10]);
      expect(b.departures.last.lineColorHex, '1A2B3C');

      final fb = await c.fetch(const _Req.global(lat: 51.507, lng: -0.127));
      expect(
        (fb.station, fb.sourceLabel),
        ('Charing Cross', 'National Rail'),
      );
      expect(fb.departures.single.destination, 'Dartford');
    },
  );

  test('radius clamp, search fallback, distant-city rejection', () async {
    final urls = <Uri>[];
    final c = _client((r) async {
      urls.add(r.url);
      if (r.url.path == _tlStops) {
        final q = r.url.queryParameters;
        return _tl(switch ((q['lat'], q['search'])) {
          ('37.2', _) || ('37.788', _) => const [],
          (final String _, _) => [_st('s-o', 'Nowhere Close')],
          (_, 'Central') => [_st('s-1', 'Central')],
          (_, 'Union Sq SF') => [
            _st('s-nyc', 'Union Sq SF', 40.7359, -73.9904),
          ],
          _ => [_st('s-sf', 'Union Square', 37.11, -122.11)],
        });
      }
      return _sample(r.url.path.contains('s-1') ? 'Central' : 'Union Square');
    });

    const bigR = _Req.global(lat: 37.2, lng: -122.1, radiusMeters: 99999);
    await expectLater(c.fetch(bigR), throwsA(isA<_Ex>()));
    expect(urls.map((u) => u.queryParameters['radius']), ['400', '10000']);

    urls.clear();
    await c.fetch(const _Req.global(stopName: 'Central'));
    final sq = urls.first.queryParameters;
    expect((sq['search'], sq.containsKey('lat')), ('Central', false));

    urls.clear();
    final fb = await c.fetch(
      const _Req.global(stopName: 'Union Square', lat: 37.1, lng: -122.1),
    );
    expect(fb.station, 'Union Square');
    expect(urls.any((u) => u.queryParameters.containsKey('lat')), isTrue);
    expect(
      urls.any((u) => u.queryParameters['search'] == 'Union Square'),
      isTrue,
    );

    const farReq = _Req.global(
      stopName: 'Union Sq SF',
      lat: 37.788,
      lng: -122.4075,
    );
    await expectLater(
      c.fetch(farReq),
      _err('No transit stops found matching "Union Sq SF"'),
    );
  });

  test('scheduled board, partial/all errors, and TTL cache', () async {
    var now = _tT;
    var calls = 0;
    final c = _client((r) async {
      if (r.url.path == _tlStops) {
        return _tl(switch (r.url.queryParameters['search']) {
          'Sched' => [_st('s-sc', 'Sched')],
          'Partial' => [_st('s-bad', 'Partial'), _st('s-ok', 'Partial')],
          _ => [_st('s-bad', 'Broken')],
        });
      }
      if (r.url.path.contains('s-bad')) return http.Response('err', 500);
      if (r.url.path.contains('s-sc')) {
        calls++;
        return _deps('Sched', [_dep(ln: 'L1', sched: '${_dT}18:30:00Z')]);
      }
      return _deps('Partial', [_dep(ln: 'Line 1', est: '${_dT}18:25:00Z')]);
    }, now: () => now);

    const sReq = _Req.global(stopName: 'Sched');
    final sc = await c.fetch(sReq);
    expect((sc.live, sc.statusLabel), (false, 'Scheduled'));
    await c.fetch(sReq);
    now = now.add(const Duration(seconds: 61));
    await c.fetch(sReq);
    expect(calls, 2);

    final p = await c.fetch(const _Req.global(stopName: 'Partial'));
    expect(p.departures.single.destination, 'Line 1');
    await expectLater(
      c.fetch(const _Req.global(stopName: 'Broken')),
      _err('500'),
    );
  });

  test('soft deadline returns fast, upgrades cache, keeps nearest', () async {
    final g1 = Completer<void>();
    var slowCalls = 0;
    final c1 = _client((r) async {
      if (r.url.path == _tlStops) {
        return _tl([
          _st('s-slow', 'Central', 37.0001, -122),
          _st('s-fast', 'Central', 37.0002, -122),
        ]);
      }
      if (r.url.path.contains('s-slow')) {
        slowCalls++;
        await g1.future;
      }
      return _sample('Central');
    }, soft: const Duration(milliseconds: 50));

    const req = _Req.global(lat: 37, lng: -122);
    final partial = await c1.fetch(req);
    expect((partial.station, partial.departures.length), ('Central', 1));
    g1.complete();
    await Future<void>.delayed(Duration.zero);
    expect(((await c1.fetch(req)).departures.length, slowCalls), (2, 1));

    final g2 = Completer<void>();
    final c2 = _client((r) async {
      if (r.url.path == _tlStops) {
        return _tl([
          _st('s-near', 'Near', 37.0001, -122),
          _st('s-far', 'Far', 37.01, -122),
        ]);
      }
      if (r.url.path.contains('s-near')) {
        await g2.future;
        return _sample('Near');
      }
      return _sample('Far');
    }, soft: const Duration(milliseconds: 50));
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: 150),
      ).then((_) => g2.complete()),
    );
    expect((await c2.fetch(req)).station, 'Near');
  });

  test('deduplicates concurrent fetches and retries after failure', () async {
    var depCalls = 0;
    var stopCalls = 0;
    var tries = 0;
    final bGate = Completer<void>();
    final sGate = Completer<void>();
    final c = _client((r) async {
      if (r.url.path == '/transit/stops') {
        stopCalls++;
        await sGate.future;
        return _siriStops([('15184', 'Market St')]);
      }
      if (r.url.path == _tlStops) {
        if (r.url.queryParameters['search'] == 'Retry' && ++tries == 1) {
          return http.Response('err', 500);
        }
        return _tl([_st('s-1', 'Central')]);
      }
      depCalls++;
      await bGate.future;
      return _sample('Central', '2126-07-05T18:30:00Z');
    });

    const req = _Req.global(stopName: 'Central');
    final f1 = c.fetch(req);
    final f2 = c.fetch(req);
    bGate.complete();
    final boards = await Future.wait([f1, f2]);
    expect((identical(boards[0], boards[1]), depCalls), (true, 1));

    final s1 = c.stopsForAgency('SF');
    final s2 = c.stopsForAgency('SF');
    sGate.complete();
    final stops = await Future.wait([s1, s2]);
    expect((identical(stops[0], stops[1]), stopCalls), (true, 1));

    const retry = _Req.global(stopName: 'Retry');
    await expectLater(c.fetch(retry), throwsA(isA<_Ex>()));
    expect((await c.fetch(retry)).station, 'Central');
  });
}
