import 'dart:convert';

import 'package:bayhop/weather/weather.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('OpenMeteoForecastClient', () {
    test('sends the expected request URL and query parameters', () async {
      late http.Request sentRequest;
      final client = OpenMeteoForecastClient(
        baseUrl: 'https://weather.test',
        httpClient: MockClient((request) async {
          sentRequest = request;
          return http.Response(
            jsonEncode({
              'timezone': 'America/Los_Angeles',
              'utc_offset_seconds': -25200,
              'current': {'temperature_2m': 18.4, 'weather_code': 61},
            }),
            200,
          );
        }),
      );

      await client.fetchCurrent(latitude: 37.776, longitude: -122.408);

      expect(sentRequest.method, 'GET');
      expect(sentRequest.url.path, '/v1/forecast');
      expect(sentRequest.url.queryParameters['latitude'], '37.776');
      expect(sentRequest.url.queryParameters['longitude'], '-122.408');
      expect(
        sentRequest.url.queryParameters['current'],
        'temperature_2m,weather_code',
      );
      expect(sentRequest.url.queryParameters['timezone'], 'auto');
    });

    test('parses a successful forecast response', () async {
      final client = OpenMeteoForecastClient(
        now: () => DateTime.utc(2026, 7, 4, 12),
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'timezone': 'America/Los_Angeles',
              'utc_offset_seconds': -25200,
              'current': {'temperature_2m': 18.4, 'weather_code': 61},
            }),
            200,
          );
        }),
      );

      final snapshot = await client.fetchCurrent(
        latitude: 37.776,
        longitude: -122.408,
      );

      expect(snapshot.temperatureC, 18.4);
      expect(snapshot.weatherCode, 61);
      expect(snapshot.timezone, 'America/Los_Angeles');
      expect(snapshot.utcOffsetSeconds, -25200);
      expect(snapshot.fetchedAt, DateTime.utc(2026, 7, 4, 12));
    });

    test('maps weather codes to short labels', () {
      WeatherSnapshot snapshotFor(int? code) {
        return WeatherSnapshot(
          fetchedAt: DateTime.utc(2026),
          weatherCode: code,
        );
      }

      expect(snapshotFor(0).weatherLabel, 'clear sky');
      expect(snapshotFor(2).weatherLabel, 'partly cloudy');
      expect(snapshotFor(61).weatherLabel, 'rain');
      expect(snapshotFor(95).weatherLabel, 'thunderstorm');
      expect(snapshotFor(1234).weatherLabel, isNull);
    });

    test('formats a compact prompt label', () {
      final withWeather = WeatherSnapshot(
        fetchedAt: DateTime.utc(2026),
        temperatureC: 18.4,
        weatherCode: 61,
      );
      expect(withWeather.promptLabel, '18C rain');

      final withoutCode = WeatherSnapshot(
        fetchedAt: DateTime.utc(2026),
        temperatureC: 18.4,
      );
      expect(withoutCode.promptLabel, '18C');

      final withoutTemperature = WeatherSnapshot(fetchedAt: DateTime.utc(2026));
      expect(withoutTemperature.promptLabel, 'unknown');
    });

    test('throws a WeatherException on a non-200 response', () async {
      final client = OpenMeteoForecastClient(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );

      await expectLater(
        client.fetchCurrent(latitude: 37.776, longitude: -122.408),
        throwsA(isA<WeatherException>()),
      );
    });
  });
}
