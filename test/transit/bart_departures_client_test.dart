import 'dart:convert';

import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

final DateTime _t0 = DateTime.parse('2026-06-26T12:00:00Z');
const _p = '2026-06-26T12:';
const _rel = 'RelativeDepartureMinutes';
const _exp = 'ExpectedDepartureTime';

Future<LiveDepartureBoard> _fetch(
  Object body, {
  String st = 'EMBR',
  String proxy = '',
  String key = 'k',
  void Function(Uri)? onUrl,
}) => BartDeparturesClient(
  bartApiKey: key,
  proxyBaseUrl: proxy,
  now: () => _t0,
  httpClient: MockClient((r) async {
    onUrl?.call(r.url);
    return http.Response(body is String ? body : jsonEncode(body), 200);
  }),
).fetchDepartures(st);

Map<String, Object?> _bart(String dest, List<Object?> est) => {
  'root': {
    'station': [
      {
        'name': 'Embarcadero',
        'etd': [
          {'destination': dest, 'estimate': est},
        ],
      },
    ],
  },
};

Matcher _err(String s) => throwsA(
  isA<BartDeparturesException>().having((e) => e.message, 'msg', contains(s)),
);

void main() {
  test('returns planned connector departures for OAKL', () async {
    final c = BartDeparturesClient(httpClient: unexpectedHttpClient('BART'));
    final b = await c.fetchDepartures('OAKL');
    expect((b.station, b.live), ('Oakland Airport', false));
    expect((b.departures.length, b.departures.first.line), (3, 'bart-beige'));
    expect(b.departures.first.destination, 'Coliseum');
  });

  test('resolves station names, demo key, and live estimates', () async {
    late Uri url;
    final body = _bart('Richmond', [
      {'minutes': '4', 'platform': '2', 'color': 'RED'},
    ]);
    final b = await _fetch(
      body,
      st: 'Embarcadero',
      key: '',
      onUrl: (u) => url = u,
    );
    expect(
      (url.queryParameters['orig'], url.queryParameters['key']),
      ('EMBR', 'MW9S-E7SL-26DU-VV8V'),
    );
    final d = b.departures.single;
    expect((b.station, d.line, d.minutes), ('Embarcadero', 'bart-red', 4));
    expect(d.serviceTime, _t0.add(const Duration(minutes: 4)));
    expect((d.serviceTimeKind, d.timeStatusLabel), (_rel, 'BART estimate'));
  });

  test('uses fresh proxy service times and falls back otherwise', () async {
    final b = await _fetch({
      'kind': 'departures',
      'station': 'Embarcadero',
      'fetchedAt': '${_p}00:00Z',
      'list': [
        for (final r in [
          ('muni-n', 'Exact', 99, '${_p}04:00Z', _exp, 'Expected'),
          ('bart-red', 'Rel', 2, '${_p}10:00Z', _rel, 'BART estimate'),
          ('muni-t', 'Stale', 3, '2026-06-26T11:55:00Z', _exp, 'Expected'),
        ])
          {
            'line': r.$1,
            'dest': r.$2,
            'mins': r.$3,
            'serviceTime': r.$4,
            'serviceTimeKind': r.$5,
            'timeStatusLabel': r.$6,
          },
      ],
    }, proxy: 'https://example.test/departures/');
    final by = {for (final d in b.departures) d.destination: d};
    for (final (k, m, iso, kind, lbl) in [
      ('Exact', 4, '${_p}04:00Z', _exp, 'Expected'),
      ('Rel', 2, '${_p}02:00Z', _rel, 'BART estimate'),
      ('Stale', 3, '${_p}03:00Z', _rel, 'BART estimate'),
    ]) {
      final d = by[k]!;
      expect((d.minutes, d.serviceTime), (m, DateTime.parse(iso)));
      expect((d.serviceTimeKind, d.timeStatusLabel), (kind, lbl));
    }
  });

  test('surfaces nested errors, unknown names, and empty warnings', () async {
    const err =
        '{"root": {"message": {"error": "Invalid station abbreviation"}}}';
    const warn =
        '{"root": {"message": {"warning": "No data matched"}, '
        '"station": [{"name": "Test"}]}}';
    final noNet = BartDeparturesClient(
      httpClient: unexpectedHttpClient('BART'),
    );
    await expectLater(_fetch(err, st: 'XXXX'), _err('Invalid station'));
    await expectLater(
      noNet.fetchDepartures('Definitely Not A Station'),
      _err('Invalid station'),
    );
    await expectLater(_fetch(warn), _err('No data matched'));
  });

  test('single-object payload, neutral colors, skips bad minutes', () async {
    const one =
        '{"root": {"station": {"name": "Embarcadero", '
        '"etd": {"destination": "Dublin/Pleasanton", "estimate": '
        '{"minutes": "Leaving", "platform": "1", "color": "BLUE"}}}}}';
    final s = (await _fetch(one)).departures.single;
    expect((s.line, s.destination), ('bart-blue', 'Dublin/Pleasanton'));
    expect((s.minutes, s.platform), (0, '1'));

    final mixed = _bart('Mystery', [
      {'minutes': 'Delayed', 'color': 'RED'},
      {'minutes': '--', 'color': 'BLUE'},
      {'minutes': '7', 'color': 'PURPLE'},
      {'minutes': '9', 'color': ''},
    ]);
    final deps = (await _fetch(mixed)).departures;
    expect(deps.map((d) => d.line), ['unknown', 'unknown']);
    expect(deps.map((d) => d.minutes), [7, 9]);
  });
}
