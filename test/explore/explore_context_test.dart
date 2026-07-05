import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExploreContextController', () {
    test('reports no-city fallbacks when nothing is known', () {
      final harness = _Harness();
      addTearDown(harness.dispose);

      final context = harness.controller.toPromptContext();
      expect(context, contains('City: not selected'));
      expect(context, contains('Local time in city: unknown.'));
      expect(context, contains('Weather in city: unknown.'));
      expect(context, contains('User mode: browsing.'));
      expect(context, contains('Grounding:'));
      expect(harness.forecast.calls, 0);
    });

    test('includes city facts, weather, and city-local time', () async {
      final harness = _Harness(city: _tokyo);
      addTearDown(harness.dispose);
      await harness.settle();

      final context = harness.controller.toPromptContext();
      expect(context, contains('City: Tokyo, JP'));
      expect(context, contains('Weather in city: 18C rain.'));
      // Fixed now is 2026-07-03 22:30 UTC; Tokyo offset +9h -> Sat 07:30.
      expect(context, contains('Local time in city: Sat 07:30.'));
      expect(harness.forecast.calls, 1);
    });

    test('caches weather within the TTL and refetches after it', () async {
      final harness = _Harness(city: _tokyo);
      addTearDown(harness.dispose);
      await harness.settle();
      expect(harness.forecast.calls, 1);

      await harness.controller.ensureFreshWeather();
      expect(harness.forecast.calls, 1);

      harness.advance(const Duration(minutes: 20));
      await harness.controller.ensureFreshWeather();
      expect(harness.forecast.calls, 2);
    });

    test('weather failure degrades to unknown', () async {
      final harness = _Harness(city: _tokyo, failWeather: true);
      addTearDown(harness.dispose);
      await harness.settle();

      final context = harness.controller.toPromptContext();
      expect(context, contains('Weather in city: unknown.'));
      expect(context, contains('Local time in city: unknown.'));
    });

    test('city change refetches weather and emits a one-shot note', () async {
      final harness = _Harness(city: _oakland);
      addTearDown(harness.dispose);
      await harness.settle();
      expect(harness.forecast.calls, 1);

      harness.city.value = _tokyo;
      await harness.settle();
      expect(harness.forecast.calls, 2);

      final first = harness.controller.toPromptContext();
      expect(first, contains('CITY CHANGED to Tokyo, JP.'));
      expect(
        harness.controller.toPromptContext(),
        isNot(contains('CITY CHANGED')),
      );
    });

    test('the first city selection emits no change note', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      harness.city.value = _tokyo;
      await harness.settle();

      expect(
        harness.controller.toPromptContext(),
        isNot(contains('CITY CHANGED')),
      );
    });

    test('infers user mode from distance to the selected city', () {
      final harness = _Harness(
        city: _oakland,
        // ~2 km from Oakland city center.
        fix: const LocationCoordinate(latitude: 37.82, longitude: -122.27),
      );
      addTearDown(harness.dispose);
      expect(harness.controller.userMode, ExploreUserMode.local);

      // ~70 km away (San Jose): between the local and browsing thresholds.
      harness.location.value = _snapshotAt(
        const LocationCoordinate(latitude: 37.33, longitude: -121.89),
      );
      expect(harness.controller.userMode, ExploreUserMode.visiting);

      // Los Angeles: far past the browsing threshold.
      harness.location.value = _snapshotAt(
        const LocationCoordinate(latitude: 34.05, longitude: -118.24),
      );
      expect(harness.controller.userMode, ExploreUserMode.browsing);
    });

    test('an explicit user-mode override wins over inference', () {
      final harness = _Harness(
        city: _oakland,
        fix: const LocationCoordinate(latitude: 37.82, longitude: -122.27),
      );
      addTearDown(harness.dispose);

      harness.preferences.value = const ExplorePreferences(
        userModeOverride: ExploreUserMode.planning,
      );
      expect(harness.controller.userMode, ExploreUserMode.planning);
    });

    test('includes preference and game facts when set', () {
      final harness = _Harness();
      addTearDown(harness.dispose);

      harness.preferences.value = const ExplorePreferences(
        interests: ['food', 'art'],
        budget: ExploreBudget.low,
        walking: ExploreWalking.low,
      );
      harness.games.startGame(
        const ActiveGameProgress(
          gameType: 'transit_bingo',
          title: 'Transit Bingo',
          checkpoints: [
            GameCheckpoint(label: 'Ride a train'),
            GameCheckpoint(label: 'Spot a mural'),
          ],
        ),
      );

      final context = harness.controller.toPromptContext();
      expect(context, contains('interests=food,art'));
      expect(context, contains(r'budget=$'));
      expect(context, contains('Transit Bingo'));
    });
  });
}

const _oakland = SelectedCity(
  name: 'Oakland',
  countryCode: 'US',
  latitude: 37.8044,
  longitude: -122.2712,
  timezone: 'America/Los_Angeles',
);

const _tokyo = SelectedCity(
  name: 'Tokyo',
  countryCode: 'JP',
  latitude: 35.6762,
  longitude: 139.6503,
  timezone: 'Asia/Tokyo',
);

LocationSnapshot _snapshotAt(LocationCoordinate coordinate) {
  return LocationSnapshot.available(
    capturedAt: DateTime.utc(2026, 7, 3, 22, 30),
    fix: UserLocationFix(
      coordinate: coordinate,
      accuracyMeters: 12,
      timestamp: DateTime.utc(2026, 7, 3, 22, 30),
    ),
    nearestStop: null,
  );
}

class _Harness {
  _Harness({
    SelectedCity? city,
    LocationCoordinate? fix,
    bool failWeather = false,
  }) : city = SelectedCityController(city),
       forecast = _FakeForecastClient(fail: failWeather) {
    location = ValueNotifier(
      fix == null
          ? LocationSnapshot.idle(capturedAt: DateTime.utc(2026, 7, 3, 22, 30))
          : _snapshotAt(fix),
    );
    forecast.now = () => now;
    controller = ExploreContextController(
      cityController: this.city,
      preferencesController: preferences,
      locationListenable: location,
      forecastClient: forecast,
      gameProgress: games,
      now: () => now,
    );
  }

  DateTime now = DateTime.utc(2026, 7, 3, 22, 30);
  final SelectedCityController city;
  final preferences = ExplorePreferencesController();
  final games = GameProgressController();
  final _FakeForecastClient forecast;
  late final ValueNotifier<LocationSnapshot> location;
  late final ExploreContextController controller;

  void advance(Duration duration) {
    now = now.add(duration);
  }

  Future<void> settle() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() {
    controller.dispose();
    city.dispose();
    preferences.dispose();
    games.dispose();
    location.dispose();
  }
}

class _FakeForecastClient extends OpenMeteoForecastClient {
  _FakeForecastClient({required this.fail});

  final bool fail;
  int calls = 0;
  DateTime Function() now = DateTime.now;

  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    calls++;
    if (fail) throw const WeatherException('scripted failure');
    return WeatherSnapshot(
      fetchedAt: now(),
      temperatureC: 18.2,
      weatherCode: 61,
      timezone: 'Asia/Tokyo',
      utcOffsetSeconds: 9 * 3600,
    );
  }
}
