import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell_page.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

export '../support/fakes.dart';

const SelectedCity shellTestCity = SelectedCity(
  name: 'San Francisco',
  countryCode: 'US',
  latitude: 37.7749,
  longitude: -122.4194,
  timezone: 'America/Los_Angeles',
);

const SelectedCity londonTestCity = SelectedCity(
  name: 'London',
  latitude: 51.5074,
  longitude: -0.1278,
  countryCode: 'GB',
  timezone: 'Europe/London',
);

const List<ItineraryStop> savedItineraryStops = [
  ItineraryStop(
    localId: 'stop-1',
    title: 'Coffee',
    address: 'San Francisco, CA',
    durationMinutes: 30,
    latitude: 37.776,
    longitude: -122.408,
  ),
  ItineraryStop(
    localId: 'stop-2',
    title: 'Museum',
    address: 'San Francisco, CA',
    durationMinutes: 90,
    latitude: 37.7857,
    longitude: -122.4011,
  ),
];

typedef FakeShellLocationGateway = FakeLocationGateway;

DateTime shellTestNow() => testNow();

class ShellHarness {
  ShellHarness({
    LocationSnapshot? location,
    List<ItineraryStop> stops = const [],
    List<String> transitResponses = const [],
    List<String> exploreResponses = const [],
    bool seedCity = true,
    SelectedCity? city,
    ExplorePreferences preferences = const ExplorePreferences(),
    GameProgressState? gameProgress,
    StoredExploreSession? exploreSession,
    UserLocationGateway? locationGateway,
    LiveDeparturesClient? liveDeparturesClient,
  }) : locationController = UserLocationController(
         gateway: locationGateway ?? const GeolocatorUserLocationGateway(),
       ) {
    if (location != null) locationController.value = location;
    store = InstantItineraryStore(stops: stops);
    contextStore = InstantExploreContextStore(
      city: seedCity ? (city ?? shellTestCity) : null,
      preferences: preferences,
    );
    gameStore = InstantGameProgressStore(state: gameProgress);
    sessionStore = InstantExploreSessionStore(initial: exploreSession);
    page = BayHopShellPage(
      itineraryStore: store,
      locationController: locationController,
      transitPlanner: SavedItineraryTransitPlanner(
        client: FakeTransitRouteClient(),
      ),
      directionsClient: directionsClient = FakeDirectionsClient(),
      liveDeparturesClient: liveDeparturesClient,
      currentTime: testNow,
      forecastClient: FakeForecastClient(),
      geocodingClient: FakeGeocodingClient(),
      reverseGeocodingClient: FakeReverseGeocodingClient(),
      exploreContextStore: contextStore,
      gameProgressStore: gameStore,
      exploreSessionStore: sessionStore,
      transitModelClientBuilder: ({required systemPrompt}) =>
          transitModel = ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: transitResponses,
          ),
      exploreModelClientBuilder: ({required systemPrompt}) =>
          exploreModel = ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: exploreResponses,
          ),
    );
  }

  final UserLocationController locationController;
  late final InstantItineraryStore store;
  late final InstantExploreContextStore contextStore;
  late final InstantGameProgressStore gameStore;
  late final InstantExploreSessionStore sessionStore;
  late final BayHopShellPage page;
  late final FakeDirectionsClient directionsClient;
  late ScriptedModelClient transitModel;
  late ScriptedModelClient exploreModel;

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump();
  }

  ItineraryController itineraryOf(WidgetTester tester) =>
      tester.widget<ItineraryBadge>(find.byType(ItineraryBadge)).controller;

  void dispose() => locationController.dispose();
}

LocationSnapshot _snapshotAt(double lat, double lng) {
  final capturedAt = DateTime(2026, 6, 26, 9);
  final coord = LocationCoordinate(latitude: lat, longitude: lng);
  return LocationSnapshot.available(
    capturedAt: capturedAt,
    fix: UserLocationFix(
      coordinate: coord,
      accuracyMeters: 20,
      timestamp: capturedAt,
    ),
    nearestStop: nearestBayAreaTransitStop(coord),
  );
}

LocationSnapshot locationSnapshotNear4thAndKing() =>
    _snapshotAt(37.7751, -122.393);

LocationSnapshot locationSnapshotInLondon() => _snapshotAt(51.5074, -0.1278);

Future<void> pumpUntilShell(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 40,
}) => pumpUntil(tester, condition, maxPumps: maxPumps);

Future<void> raiseSheet(WidgetTester tester, {double by = 260}) async {
  await tester.drag(
    find.byKey(const ValueKey('transit-sheet-drag-handle')),
    Offset(0, -by),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder idleAction(String k) => find.byKey(ValueKey('idle-action-$k'));
Finder searchSuggestion(String k) =>
    find.byKey(ValueKey('search-suggestion-$k'));

Future<void> tapIdleAction(WidgetTester tester, String actionKey) async {
  final action = idleAction(actionKey);
  await raiseSheet(tester);
  await tester.ensureVisible(action);
  await tester.pump();
  await tester.tap(action);
}
