import 'package:bayhop/explore/city_search_sheet.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/location/location.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeGeocodingClient extends OpenMeteoGeocodingClient {
  final List<String> queries = [];
  List<GeocodedCity> results = const [];
  GeocodingException? error;

  @override
  Future<List<GeocodedCity>> searchCities(
    String query, {
    int count = 8,
    String language = 'en',
  }) async {
    queries.add(query);
    final failure = error;
    if (failure != null) throw failure;
    return results;
  }
}

class _FakeReverseGeocodingClient extends ReverseGeocodingClient {
  ReverseGeocodedPlace? place;

  @override
  Future<ReverseGeocodedPlace?> lookup({
    required double latitude,
    required double longitude,
  }) async {
    return place;
  }
}

void main() {
  Future<void> pumpAndOpenSheet(
    WidgetTester tester, {
    required SelectedCityController cityController,
    required OpenMeteoGeocodingClient geocodingClient,
    ReverseGeocodingClient? reverseGeocodingClient,
    ValueListenable<LocationSnapshot>? location,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return Center(
                child: ElevatedButton(
                  onPressed: () => showCitySearchSheet(
                    context,
                    cityController: cityController,
                    geocodingClient: geocodingClient,
                    reverseGeocodingClient: reverseGeocodingClient,
                    location: location,
                  ),
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('debounced search records the query and lists results', (
    tester,
  ) async {
    final cityController = SelectedCityController();
    final geocodingClient = _FakeGeocodingClient()
      ..results = const [
        GeocodedCity(
          name: 'Oakland',
          latitude: 37.8044,
          longitude: -122.2712,
          admin1: 'California',
          country: 'United States',
          timezone: 'America/Los_Angeles',
        ),
        GeocodedCity(
          name: 'Oakland Park',
          latitude: 26.17,
          longitude: -80.13,
          country: 'United States',
        ),
      ];
    addTearDown(cityController.dispose);

    await pumpAndOpenSheet(
      tester,
      cityController: cityController,
      geocodingClient: geocodingClient,
    );

    await tester.enterText(find.byType(TextField), 'Oak');
    await tester.pump(const Duration(milliseconds: 400));

    expect(geocodingClient.queries, ['Oak']);
    expect(find.text('Oakland'), findsOneWidget);
    expect(find.text('Oakland Park'), findsOneWidget);

    await tester.tap(find.text('Oakland'));
    await tester.pumpAndSettle();

    expect(cityController.value?.name, 'Oakland');
    expect(cityController.value?.latitude, 37.8044);
    expect(cityController.value?.longitude, -122.2712);
    expect(cityController.value?.timezone, 'America/Los_Angeles');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('shows a message when no cities match', (tester) async {
    final cityController = SelectedCityController();
    final geocodingClient = _FakeGeocodingClient();
    addTearDown(cityController.dispose);

    await pumpAndOpenSheet(
      tester,
      cityController: cityController,
      geocodingClient: geocodingClient,
    );

    await tester.enterText(find.byType(TextField), 'Nowhereville');
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('No cities found for "Nowhereville"'), findsOneWidget);
  });

  testWidgets('shows an unavailable message on GeocodingException', (
    tester,
  ) async {
    final cityController = SelectedCityController();
    final geocodingClient = _FakeGeocodingClient()
      ..error = const GeocodingException('boom');
    addTearDown(cityController.dispose);

    await pumpAndOpenSheet(
      tester,
      cityController: cityController,
      geocodingClient: geocodingClient,
    );

    await tester.enterText(find.byType(TextField), 'Oak');
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.text('City search is unavailable right now.'),
      findsOneWidget,
    );
  });

  testWidgets('use my location resolves a city from reverse geocoding', (
    tester,
  ) async {
    final cityController = SelectedCityController();
    final geocodingClient = _FakeGeocodingClient();
    final reverseGeocodingClient = _FakeReverseGeocodingClient()
      ..place = const ReverseGeocodedPlace(city: 'Berkeley', countryCode: 'US');
    final location = ValueNotifier<LocationSnapshot>(
      LocationSnapshot.available(
        capturedAt: DateTime(2026),
        fix: UserLocationFix(
          coordinate: const LocationCoordinate(
            latitude: 37.8715,
            longitude: -122.273,
          ),
          accuracyMeters: 10,
          timestamp: DateTime(2026),
        ),
        nearestStop: null,
      ),
    );
    addTearDown(cityController.dispose);
    addTearDown(location.dispose);

    await pumpAndOpenSheet(
      tester,
      cityController: cityController,
      geocodingClient: geocodingClient,
      reverseGeocodingClient: reverseGeocodingClient,
      location: location,
    );

    await tester.tap(find.text('Use my location'));
    await tester.pumpAndSettle();

    expect(cityController.value?.name, 'Berkeley');
    expect(cityController.value?.isApproximate, isFalse);
    expect(cityController.value?.countryCode, 'US');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets(
    'use my location falls back to "Your area" when reverse geocoding '
    'has no city',
    (tester) async {
      final cityController = SelectedCityController();
      final geocodingClient = _FakeGeocodingClient();
      final reverseGeocodingClient = _FakeReverseGeocodingClient();
      final location = ValueNotifier<LocationSnapshot>(
        LocationSnapshot.available(
          capturedAt: DateTime(2026),
          fix: UserLocationFix(
            coordinate: const LocationCoordinate(
              latitude: 37.8715,
              longitude: -122.273,
            ),
            accuracyMeters: 10,
            timestamp: DateTime(2026),
          ),
          nearestStop: null,
        ),
      );
      addTearDown(cityController.dispose);
      addTearDown(location.dispose);

      await pumpAndOpenSheet(
        tester,
        cityController: cityController,
        geocodingClient: geocodingClient,
        reverseGeocodingClient: reverseGeocodingClient,
        location: location,
      );

      await tester.tap(find.text('Use my location'));
      await tester.pumpAndSettle();

      expect(cityController.value?.name, 'Your area');
      expect(cityController.value?.isApproximate, isTrue);
    },
  );
}
