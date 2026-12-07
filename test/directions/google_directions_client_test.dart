import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

typedef _M = DirectionsTravelMode;

const _poly = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';
const _o = LocationCoordinate(latitude: 37.87, longitude: -122.27);
const _d = LocationCoordinate(latitude: 37.795, longitude: -122.393);
const _url = 'https://routes.test';
final _at = DateTime.utc(2026, 6, 27, 16);
const _tfl =
    '''
{"travelMode":"TRANSIT","staticDuration":"1200s",
"polyline":{"encodedPolyline":"$_poly"},"transitDetails":{"headsign":"Brixton",
"stopDetails":{"departureStop":{"name":"Oxford Circus","location":{"latLng":
{"latitude":51.515,"longitude":-0.1415}}},"arrivalStop":{"name":"Victoria",
"location":{"latLng":{"latitude":51.4965,"longitude":-0.1447}}}},
"transitLine":{"name":"Victoria line","nameShort":"Victoria","color":"#0019A8",
"agencies":[{"name":"Transport for London"}],"vehicle":{"type":"HEAVY_RAIL"}}}}''';

void main() {
  late http.Request sent;
  GoogleDirectionsClient mk(String Function() body) => _raw(
    MockClient((r) async {
      sent = r;
      return http.Response(body(), 200);
    }),
  );

  test('drive & walk request fields and basic route parsing', () async {
    final c = mk(() => _route(dur: '540s', dist: 4200));
    final dr = await _go(c, _M.drive);
    var b = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(sent.method, 'POST');
    expect(sent.url.toString(), '$_url/directions/v2:computeRoutes');
    final mask = sent.headers['X-Goog-FieldMask'];
    expect(mask, GoogleDirectionsClient.baseFieldMask);
    expect(b['travelMode'], 'DRIVE');
    expect(b['routingPreference'], 'TRAFFIC_AWARE');
    expect(b.containsKey('departureTime'), isFalse);
    expect((dr.mode, dr.durationMinutes), (_M.drive, 9));
    expect((dr.distanceMeters, dr.overviewPoints.length), (4200, 3));
    expect((dr.steps.length, dr.fare), (0, ''));
    expect(dr.overviewPoints.first.latitude, closeTo(38.5, 1e-9));

    await _go(c, _M.walk, _at);
    b = jsonDecode(sent.body) as Map<String, dynamic>;
    expect(b['travelMode'], 'WALK');
    expect(b.containsKey('routingPreference'), isFalse);
    expect(b.containsKey('departureTime'), isFalse);
  });

  test('transit carries departureTime and parses steps + fare', () async {
    final steps = [_walk('300s'), _bart(ll: true, head: 'Millbrae')];
    final c = mk(() => _route(fare: r'$4.20', steps: steps));
    final r = await _go(c, _M.transit, _at);
    final b = jsonDecode(sent.body) as Map<String, dynamic>;
    final mask = sent.headers['X-Goog-FieldMask'];
    expect(mask, GoogleDirectionsClient.transitFieldMask);
    expect(b['travelMode'], 'TRANSIT');
    expect(b['departureTime'], '2026-06-27T16:00:00.000Z');
    expect(b.containsKey('routingPreference'), isFalse);
    expect((r.durationMinutes, r.fare, r.steps.length), (26, r'$4.20', 2));

    final w = r.steps.first;
    expect((w.isTransit, w.travelMode, w.durationMinutes), (false, 'WALK', 5));
    expect(w.points, hasLength(3));

    final t = r.steps.last;
    expect((t.isTransit, t.transitLineId), (true, 'bart-red'));
    expect((t.transitLineColorHex, t.transitLineLabel), ('', ''));
    expect((t.transitOperatorName, t.transitHeadsign), ('', 'Millbrae'));
    expect(t.departureStopName, 'Downtown Berkeley');
    expect((t.arrivalStopName, t.durationMinutes), ('Embarcadero', 20));
    expect(t.departureStopLocation?.latitude, closeTo(37.87, 1e-9));
    expect(t.arrivalStopLocation?.longitude, closeTo(-122.397, 1e-9));
  });

  test('collapses per-turn walk steps and styles foreign transit', () async {
    final walks = [
      _walk('130s'),
      _walk('95s'),
      _walk('75s'),
      _bart(),
      _walk('70s'),
      _walk('40s'),
    ];
    final c1 = mk(() => _route(steps: walks));
    final s = (await _go(c1, _M.transit, _at)).steps;
    expect(s, hasLength(3));
    expect((s[0].isTransit, s[0].durationMinutes), (false, 5));
    expect((s[0].points.length, s[1].isTransit), (9, true));
    expect((s[2].isTransit, s[2].durationMinutes), (false, 2));
    expect(s[2].points, hasLength(6));

    final c2 = mk(() => _route(fare: r'$4.20', steps: [_walk('300s'), _tfl]));
    final t = (await _go(c2, _M.transit, _at)).steps.last;
    expect((t.isTransit, t.transitLineId), (true, 'regional-rail'));
    expect((t.transitLineColorHex, t.transitLineLabel), ('0019A8', 'Victoria'));
    expect(t.transitOperatorName, 'Transport for London');
  });

  test('handles HTTP failures, empty routes, and missing API key', () {
    const errBody = '{"error":{"message":"API key not valid."}}';
    final apiErr = _raw(MockClient((_) async => http.Response(errBody, 400)));
    expect(() => _go(apiErr, _M.drive), _throws('API key not valid.'));

    final empty = mk(() => '{"routes":[]}');
    expect(() => _go(empty, _M.transit), _throws(contains('No transit route')));

    final noKey = _raw(unexpectedHttpClient('Directions'), key: '');
    expect(() => _go(noKey, _M.walk), _throws(anything));
  });
}

Future<DirectionsRoute> _go(GoogleDirectionsClient c, _M m, [DateTime? at]) =>
    c.fetchRoute(origin: _o, destination: _d, mode: m, departureTime: at);

Matcher _throws(Object msg) => throwsA(
  isA<GoogleDirectionsException>().having((e) => e.message, 'm', msg),
);

GoogleDirectionsClient _raw(http.Client h, {String key = 'k'}) =>
    GoogleDirectionsClient(apiKey: key, baseUrl: _url, httpClient: h);

String _route({
  String dur = '1560s',
  int dist = 18500,
  String? fare,
  List<String>? steps,
}) {
  final adv = fare == null
      ? ''
      : ',"travelAdvisory":{"transitFare":{"localizedText":{"text":"$fare"}}}';
  final legs = steps == null ? '' : ',"legs":[{"steps":[${steps.join(',')}]}]';
  return '''
{"routes":[{"duration":"$dur","distanceMeters":$dist,
"polyline":{"encodedPolyline":"$_poly"}$adv$legs}]}''';
}

String _walk(String dur) =>
    '''
{"travelMode":"WALK","staticDuration":"$dur",
"polyline":{"encodedPolyline":"$_poly"}}''';

String _bart({bool ll = false, String? head}) {
  final hd = head == null ? '' : '"headsign":"$head",';
  final f = ll
      ? ',"location":{"latLng":{"latitude":37.87,"longitude":-122.268}}'
      : '';
  final t = ll
      ? ',"location":{"latLng":{"latitude":37.793,"longitude":-122.397}}'
      : '';
  return '''
{"travelMode":"TRANSIT","staticDuration":"1200s",
"polyline":{"encodedPolyline":"$_poly"},"transitDetails":{$hd
"stopDetails":{"departureStop":{"name":"Downtown Berkeley"$f},
"arrivalStop":{"name":"Embarcadero"$t}},"transitLine":
{"name":"BART Red Line","nameShort":"Red","agencies":[{"name":"BART"}],
"vehicle":{"type":"HEAVY_RAIL"}}}}''';
}
