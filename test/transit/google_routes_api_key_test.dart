import 'package:bayhop/transit/google_routes_api_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('googleRoutesApiKey', () {
    test('prefers the routes key when both environment keys are set', () {
      expect(
        googleRoutesApiKey(routesKey: 'routes-key', mapsKey: 'maps-key'),
        'routes-key',
      );
    });

    // Under `flutter test` neither dart-define is set, so the environment
    // defaults below resolve to the empty string.
    test('falls back to the maps key when no routes key is configured', () {
      expect(googleRoutesApiKey(mapsKey: 'maps-key'), 'maps-key');
    });

    test('an explicit key beats both environment keys', () {
      expect(
        googleRoutesApiKey(
          explicit: ' explicit-key ',
          routesKey: 'routes-key',
          mapsKey: 'maps-key',
        ),
        'explicit-key',
      );
    });

    test('a blank explicit key defers to the environment', () {
      expect(
        googleRoutesApiKey(explicit: '  ', routesKey: 'routes-key'),
        'routes-key',
      );
    });

    test('resolves empty when nothing is configured', () {
      expect(googleRoutesApiKey(), isEmpty);
    });
  });
}
