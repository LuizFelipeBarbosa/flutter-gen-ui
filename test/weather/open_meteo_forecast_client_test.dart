import 'package:bayhop/weather/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _json =
    '{"timezone":"America/Los_Angeles","utc_offset_seconds":-25200,'
    '"current":{"temperature_2m":18.4,"weather_code":61}}';

void main() {
  test(
    'OpenMeteoForecastClient request, parsing, labels, and errors',
    () async {
      late http.Request sent;
      final at = DateTime.utc(2026, 7, 4, 12);
      final c = OpenMeteoForecastClient(
        baseUrl: 'https://weather.test',
        now: () => at,
        httpClient: MockClient((r) async {
          sent = r;
          return http.Response(_json, 200);
        }),
      );
      final s = await c.fetchCurrent(latitude: 37.776, longitude: -122.408);
      expect((sent.method, sent.url.path), ('GET', '/v1/forecast'));
      expect(sent.url.queryParameters, {
        'latitude': '37.776',
        'longitude': '-122.408',
        'current': 'temperature_2m,weather_code',
        'timezone': 'auto',
      });
      expect((s.temperatureC, s.weatherCode, s.fetchedAt), (18.4, 61, at));
      expect((s.timezone, s.utcOffsetSeconds), ('America/Los_Angeles', -25200));

      final err = OpenMeteoForecastClient(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );
      await expectLater(
        err.fetchCurrent(latitude: 37.776, longitude: -122.408),
        throwsA(isA<WeatherException>()),
      );

      WeatherSnapshot mk({double? t, int? c}) =>
          WeatherSnapshot(fetchedAt: at, temperatureC: t, weatherCode: c);
      expect([0, 2, 61, 95, 1234].map((c) => mk(c: c).weatherLabel), [
        'clear sky',
        'partly cloudy',
        'rain',
        'thunderstorm',
        null,
      ]);
      expect(
        [
          mk(t: 18.4, c: 61).promptLabel,
          mk(t: 18.4).promptLabel,
          mk().promptLabel,
        ],
        ['18C rain', '18C', 'unknown'],
      );
    },
  );
}
