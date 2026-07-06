import 'package:bayhop/location/location.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('nearestBayAreaTransitStop', () {
    test('finds Powell St near Union Square', () {
      final nearest = nearestBayAreaTransitStop(
        const LocationCoordinate(
          latitude: 37.7858,
          longitude: -122.4064,
        ),
      );

      expect(nearest, isNotNull);
      expect(nearest!.stop.name, 'Powell St');
      expect(nearest.stop.bartAbbr, 'POWL');
      expect(nearest.distanceMeters, lessThan(250));
    });

    test('finds San Jose Diridon in downtown San Jose', () {
      final nearest = nearestBayAreaTransitStop(
        const LocationCoordinate(
          latitude: 37.3297,
          longitude: -121.9024,
        ),
      );

      expect(nearest, isNotNull);
      expect(nearest!.stop.name, 'San Jose Diridon');
      expect(nearest.stop.operatorName, 'Caltrain');
      expect(nearest.distanceMeters, lessThan(100));
    });

    test('returns null for an empty candidate list', () {
      final nearest = nearestBayAreaTransitStop(
        const LocationCoordinate(latitude: 37.8, longitude: -122.4),
        stops: const [],
      );

      expect(nearest, isNull);
    });

    test('resolves Embarcadero for a nearby SF coordinate', () {
      final nearest = nearestBayAreaTransitStop(
        const LocationCoordinate(latitude: 37.7929, longitude: -122.3970),
      );

      expect(nearest, isNotNull);
      expect(nearest!.stop.name, 'Embarcadero');
    });

    test('returns null for a coordinate outside the Bay Area', () {
      final nearest = nearestBayAreaTransitStop(
        const LocationCoordinate(latitude: 51.5074, longitude: -0.1278),
      );

      expect(nearest, isNull);
    });

    test(
      'returns null past the distance cap but resolves with a larger cap',
      () {
        const stop = BayAreaTransitStop(
          id: 'test-stop',
          name: 'Test Stop',
          operatorName: 'Test',
          mode: TransitStopMode.bus,
          coordinate: LocationCoordinate(
            latitude: 37.7749,
            longitude: -122.4194,
          ),
        );
        const farCoordinate = LocationCoordinate(
          latitude: 37.8049,
          longitude: -122.4194,
        );
        final distance = farCoordinate.distanceTo(stop.coordinate);
        expect(distance, greaterThan(nearestTransitStopMaxDistanceMeters));

        expect(
          nearestBayAreaTransitStop(farCoordinate, stops: const [stop]),
          isNull,
        );
        expect(
          nearestBayAreaTransitStop(
            farCoordinate,
            stops: const [stop],
            maxDistanceMeters: double.infinity,
          )?.stop.id,
          'test-stop',
        );
      },
    );
  });
}
