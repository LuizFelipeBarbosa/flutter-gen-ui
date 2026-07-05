import 'dart:convert';

import 'package:bayhop/location/location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('ReverseGeocodingClient', () {
    test(
      'parses a successful response and prefers city over locality',
      () async {
        late http.Request sentRequest;
        final client = ReverseGeocodingClient(
          baseUrl: 'https://reverse-geocoding.test',
          httpClient: MockClient((request) async {
            sentRequest = request;
            return http.Response(
              jsonEncode({
                'city': 'Oakland',
                'locality': 'Downtown Oakland',
                'principalSubdivision': 'California',
                'countryName': 'United States',
                'countryCode': 'US',
              }),
              200,
            );
          }),
        );

        final place = await client.lookup(
          latitude: 37.8044,
          longitude: -122.2712,
        );

        expect(sentRequest.method, 'GET');
        expect(sentRequest.url.path, '/data/reverse-geocode-client');
        expect(sentRequest.url.queryParameters['latitude'], '37.8044');
        expect(sentRequest.url.queryParameters['longitude'], '-122.2712');
        expect(sentRequest.url.queryParameters['localityLanguage'], 'en');

        expect(place, isNotNull);
        expect(place!.city, 'Oakland');
        expect(place.locality, 'Downtown Oakland');
        expect(place.principalSubdivision, 'California');
        expect(place.countryName, 'United States');
        expect(place.countryCode, 'US');
        expect(place.bestCityLabel, 'Oakland');
      },
    );

    test('falls back to locality when city is missing', () async {
      final client = ReverseGeocodingClient(
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({'locality': 'Downtown Oakland'}),
            200,
          );
        }),
      );

      final place = await client.lookup(
        latitude: 37.8044,
        longitude: -122.2712,
      );

      expect(place?.bestCityLabel, 'Downtown Oakland');
    });

    test('returns null on a non-200 response', () async {
      final client = ReverseGeocodingClient(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );

      final place = await client.lookup(
        latitude: 37.8044,
        longitude: -122.2712,
      );

      expect(place, isNull);
    });

    test('returns null on malformed JSON', () async {
      final client = ReverseGeocodingClient(
        httpClient: MockClient((_) async => http.Response('not json', 200)),
      );

      final place = await client.lookup(
        latitude: 37.8044,
        longitude: -122.2712,
      );

      expect(place, isNull);
    });

    test('returns null when the underlying client throws', () async {
      final client = ReverseGeocodingClient(
        httpClient: MockClient((_) async {
          throw http.ClientException('socket closed');
        }),
      );

      final place = await client.lookup(
        latitude: 37.8044,
        longitude: -122.2712,
      );

      expect(place, isNull);
    });
  });
}
