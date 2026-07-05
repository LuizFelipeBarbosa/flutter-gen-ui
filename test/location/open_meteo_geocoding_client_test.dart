import 'dart:convert';

import 'package:bayhop/location/location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('OpenMeteoGeocodingClient', () {
    test('sends the expected request URL and query parameters', () async {
      late http.Request sentRequest;
      final client = OpenMeteoGeocodingClient(
        baseUrl: 'https://geocoding.test',
        httpClient: MockClient((request) async {
          sentRequest = request;
          return http.Response(jsonEncode({'results': <Object?>[]}), 200);
        }),
      );

      await client.searchCities('Oakland', count: 5, language: 'fr');

      expect(sentRequest.method, 'GET');
      expect(sentRequest.url.path, '/v1/search');
      expect(sentRequest.url.queryParameters['name'], 'Oakland');
      expect(sentRequest.url.queryParameters['count'], '5');
      expect(sentRequest.url.queryParameters['language'], 'fr');
      expect(sentRequest.url.queryParameters['format'], 'json');
    });

    test('parses a two-result payload', () async {
      final client = OpenMeteoGeocodingClient(
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({
              'results': [
                {
                  'name': 'Oakland',
                  'admin1': 'California',
                  'country': 'United States',
                  'latitude': 37.8044,
                  'longitude': -122.2712,
                  'timezone': 'America/Los_Angeles',
                },
                {
                  'name': 'Oakland',
                  'admin1': 'Maryland',
                  'country': 'United States',
                  'latitude': 39.0,
                  'longitude': -76.0,
                  'timezone': 'America/New_York',
                },
              ],
            }),
            200,
          );
        }),
      );

      final cities = await client.searchCities('Oakland');

      expect(cities, hasLength(2));
      expect(cities.first.name, 'Oakland');
      expect(cities.first.admin1, 'California');
      expect(cities.first.country, 'United States');
      expect(cities.first.latitude, 37.8044);
      expect(cities.first.longitude, -122.2712);
      expect(cities.first.timezone, 'America/Los_Angeles');
      expect(cities.first.displayLabel, 'Oakland, California, United States');
    });

    test('returns an empty list when the results key is absent', () async {
      final client = OpenMeteoGeocodingClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );

      final cities = await client.searchCities('Oakland');

      expect(cities, isEmpty);
    });

    test(
      'returns an empty list without an HTTP call for an empty query',
      () async {
        var called = false;
        final client = OpenMeteoGeocodingClient(
          httpClient: MockClient((_) async {
            called = true;
            return http.Response('{}', 200);
          }),
        );

        final cities = await client.searchCities('   ');

        expect(cities, isEmpty);
        expect(called, isFalse);
      },
    );

    test('throws a GeocodingException on a non-200 response', () async {
      final client = OpenMeteoGeocodingClient(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );

      await expectLater(
        client.searchCities('Oakland'),
        throwsA(isA<GeocodingException>()),
      );
    });
  });
}
