import 'package:bayhop/location/location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../support/fakes.dart';

const _geoJson = '''
{"results":[{"name":"Oakland","admin1":"California","country":"United States",
"latitude":37.8044,"longitude":-122.2712,"timezone":"America/Los_Angeles"},
{"name":"Oakland","admin1":"Maryland","country":"United States",
"latitude":39.0,"longitude":-76.0,"timezone":"America/New_York"}]}''';
const _revJson = '''
{"city":"Oakland","locality":"Downtown Oakland","countryCode":"US",
"principalSubdivision":"California","countryName":"United States"}''';

LocationCoordinate _pt(double lat, double lng) =>
    LocationCoordinate(latitude: lat, longitude: lng);

MockClient _res(String body, [int status = 200]) =>
    MockClient((_) async => http.Response(body, status));

Future<ReverseGeocodedPlace?> _rev(http.Client h) => ReverseGeocodingClient(
  baseUrl: 'https://rev.test',
  httpClient: h,
).lookup(latitude: 37.8044, longitude: -122.2712);

Future<List<GeocodedCity>> _geo(http.Client h, [String q = 'x']) =>
    OpenMeteoGeocodingClient(httpClient: h).searchCities(q);

void main() {
  test('OpenMeteoGeocodingClient & ReverseGeocodingClient', () async {
    late http.Request sent;
    MockClient cap(String body) => MockClient((r) async {
      sent = r;
      return http.Response(body, 200);
    });

    final g = OpenMeteoGeocodingClient(
      baseUrl: 'https://g.test',
      httpClient: cap(_geoJson),
    );
    final list = await g.searchCities('Oakland', count: 5, language: 'fr');
    expect((sent.method, sent.url.path), ('GET', '/v1/search'));
    expect(sent.url.queryParameters, {
      'name': 'Oakland',
      'count': '5',
      'language': 'fr',
      'format': 'json',
    });
    final f = list.first;
    expect((list.length, f.name, f.admin1), (2, 'Oakland', 'California'));
    expect((f.country, f.timezone), ('United States', 'America/Los_Angeles'));
    expect((f.latitude, f.longitude), (37.8044, -122.2712));
    expect(f.displayLabel, 'Oakland, California, United States');

    expect(await _geo(_res('{}')), isEmpty);
    expect(await _geo(unexpectedHttpClient('Geo'), '   '), isEmpty);
    await expectLater(_geo(_res('', 500)), throwsA(isA<GeocodingException>()));

    final p = await _rev(cap(_revJson));
    expect(sent.method, 'GET');
    expect(sent.url.path, '/data/reverse-geocode-client');
    expect(sent.url.queryParameters, {
      'latitude': '37.8044',
      'longitude': '-122.2712',
      'localityLanguage': 'en',
    });
    expect((p?.city, p?.locality), ('Oakland', 'Downtown Oakland'));
    expect((p?.principalSubdivision, p?.countryCode), ('California', 'US'));
    expect((p?.countryName, p?.bestCityLabel), ('United States', 'Oakland'));

    final fb = await _rev(_res('{"locality":"Downtown Oakland"}'));
    expect(fb?.bestCityLabel, 'Downtown Oakland');
    for (final cli in [
      _res('', 500),
      _res('not json'),
      MockClient((_) async => throw http.ClientException('socket closed')),
    ]) {
      expect(await _rev(cli), isNull);
    }
  });

  test('nearestBayAreaTransitStop & LocationSnapshot.promptContext', () {
    const near = nearestBayAreaTransitStop;
    final powell = near(_pt(37.7846, -122.4078))!;
    expect((powell.stop.name, powell.stop.bartAbbr), ('Powell St', 'POWL'));
    expect(powell.distanceMeters, lessThan(250));
    final unionSq = near(_pt(37.7867, -122.4063))!;
    expect(unionSq.stop.name, 'Union Square/Market St');

    final dir = near(_pt(37.3297, -121.9024))!;
    expect(dir.stop.name, 'San Jose Diridon');
    expect(dir.stop.operatorName, 'Caltrain');
    expect(dir.distanceMeters, lessThan(100));

    final emb = near(_pt(37.7929, -122.3970));
    expect(emb?.stop.name, 'Embarcadero');
    expect(near(_pt(37.8, -122.4), stops: const []), isNull);
    expect(near(_pt(51.5074, -0.1278)), isNull);

    final stop = BayAreaTransitStop(
      id: 'test-stop',
      name: 'Test Stop',
      operatorName: 'Test',
      mode: TransitStopMode.bus,
      coordinate: _pt(37.7749, -122.4194),
    );
    final far = _pt(37.8049, -122.4194);
    final dist = far.distanceTo(stop.coordinate);
    expect(dist, greaterThan(nearestTransitStopMaxDistanceMeters));
    expect(near(far, stops: [stop]), isNull);
    final hit = near(far, stops: [stop], maxDistanceMeters: double.infinity);
    expect(hit?.stop.id, 'test-stop');

    final at = DateTime(2026, 6, 26, 9, 5);
    final pStop = bayAreaTransitStops.firstWhere((s) => s.id == 'bart-powell');
    final fix = UserLocationFix(
      coordinate: pStop.coordinate,
      accuracyMeters: 12.4,
      timestamp: at,
    );
    final avail = LocationSnapshot.available(
      capturedAt: at,
      fix: fix,
      nearestStop: NearestTransitStop(stop: pStop, distanceMeters: 42),
    );
    expect(
      avail.promptContext,
      'User location snapshot: nearest stop Powell St (BART), '
      '42 m away, coordinates 37.78447, -122.40797, '
      'accuracy about 12 m, BART abbreviation POWL.',
    );
    expect(
      LocationSnapshot.permissionDenied(capturedAt: at).promptContext,
      'User location snapshot: unavailable '
      "(Location permission was denied.). Do not infer the user's current "
      'station or neighborhood.',
    );
    expect(LocationSnapshot.idle(capturedAt: at).promptContext, isNull);
  });
}
