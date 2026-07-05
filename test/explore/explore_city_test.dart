import 'package:bayhop/explore/explore_city.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SelectedCity', () {
    test('round-trips through json', () {
      const city = SelectedCity(
        name: 'Oakland',
        admin1: 'California',
        country: 'United States',
        countryCode: 'US',
        latitude: 37.8044,
        longitude: -122.2712,
        timezone: 'America/Los_Angeles',
        isApproximate: true,
      );

      final decoded = SelectedCity.fromJson(city.toJson());

      expect(decoded.name, city.name);
      expect(decoded.admin1, city.admin1);
      expect(decoded.country, city.country);
      expect(decoded.countryCode, city.countryCode);
      expect(decoded.latitude, city.latitude);
      expect(decoded.longitude, city.longitude);
      expect(decoded.timezone, city.timezone);
      expect(decoded.isApproximate, city.isApproximate);
    });

    test('tryParse rejects values missing required fields', () {
      expect(SelectedCity.tryParse('not a map'), isNull);
      expect(SelectedCity.tryParse(<String, Object?>{}), isNull);
      expect(
        SelectedCity.tryParse({'name': 'Oakland', 'latitude': 37.8}),
        isNull,
      );
      expect(
        SelectedCity.tryParse({
          'name': 'Oakland',
          'latitude': 37.8,
          'longitude': -122.27,
        }),
        isNotNull,
      );
    });

    test('displayLabel prefers countryCode, then country, then bare name', () {
      const withCode = SelectedCity(
        name: 'Oakland',
        countryCode: 'US',
        country: 'United States',
        latitude: 0,
        longitude: 0,
      );
      const withCountryOnly = SelectedCity(
        name: 'Oakland',
        country: 'United States',
        latitude: 0,
        longitude: 0,
      );
      const bare = SelectedCity(name: 'Oakland', latitude: 0, longitude: 0);

      expect(withCode.displayLabel, 'Oakland, US');
      expect(withCountryOnly.displayLabel, 'Oakland, United States');
      expect(bare.displayLabel, 'Oakland');
    });

    test('promptFacts formats coordinates, timezone, and approximate flag', () {
      const city = SelectedCity(
        name: 'Oakland',
        countryCode: 'US',
        latitude: 37.8044,
        longitude: -122.2712,
        timezone: 'America/Los_Angeles',
      );

      expect(
        city.promptFacts(),
        'City: Oakland, US (37.80, -122.27, tz America/Los_Angeles).',
      );
    });

    test('promptFacts omits the tz clause when timezone is null', () {
      const city = SelectedCity(
        name: 'Oakland',
        countryCode: 'US',
        latitude: 37.8044,
        longitude: -122.2712,
      );

      expect(city.promptFacts(), 'City: Oakland, US (37.80, -122.27).');
    });

    test('promptFacts prefixes approximate before the city name', () {
      const city = SelectedCity(
        name: 'Your area',
        latitude: 37.8044,
        longitude: -122.2712,
        isApproximate: true,
      );

      expect(
        city.promptFacts(),
        'City: approximate Your area (37.80, -122.27).',
      );
    });
  });
}
