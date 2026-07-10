import 'dart:async';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context_store.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell_page.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';
import 'package:geolocator/geolocator.dart';

/// The city seeded into the explore context store by default, so switching
/// to explore fires a deterministic auto-overview turn.
const SelectedCity shellTestCity = SelectedCity(
  name: 'San Francisco',
  countryCode: 'US',
  latitude: 37.7749,
  longitude: -122.4194,
  timezone: 'America/Los_Angeles',
);

/// Shared harness for pumping the map-first shell with injected fakes.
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
      currentTime: shellTestNow,
      forecastClient: FakeForecastClient(),
      geocodingClient: FakeGeocodingClient(),
      reverseGeocodingClient: FakeReverseGeocodingClient(),
      exploreContextStore: contextStore,
      gameProgressStore: gameStore,
      exploreSessionStore: sessionStore,
      transitModelClientBuilder: ({required systemPrompt}) {
        return transitModel = ScriptedModelClient(
          systemPrompt: systemPrompt,
          responses: transitResponses,
        );
      },
      exploreModelClientBuilder: ({required systemPrompt}) {
        return exploreModel = ScriptedModelClient(
          systemPrompt: systemPrompt,
          responses: exploreResponses,
        );
      },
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

  /// The shell-owned itinerary controller, reached through the badge widget.
  ItineraryController itineraryOf(WidgetTester tester) {
    return tester
        .widget<ItineraryBadge>(find.byType(ItineraryBadge))
        .controller;
  }

  void dispose() {
    locationController.dispose();
  }
}

/// A store that loads instantly with seeded stops and counts saves.
class InstantItineraryStore extends ItineraryStore {
  InstantItineraryStore({this.stops = const []});

  final List<ItineraryStop> stops;
  int saveCalls = 0;

  @override
  Future<List<ItineraryStop>> load() async => stops;

  @override
  Future<void> save(List<ItineraryStop> stops) async {
    saveCalls += 1;
  }
}

/// An explore-context store that loads instantly with a seeded city/prefs.
class InstantExploreContextStore extends ExploreContextStore {
  InstantExploreContextStore({
    this.city,
    this.preferences = const ExplorePreferences(),
  });

  final SelectedCity? city;
  final ExplorePreferences preferences;
  int saveCalls = 0;
  StoredExploreContext? lastSaved;

  @override
  Future<StoredExploreContext?> load() async =>
      StoredExploreContext(city: city, preferences: preferences);

  @override
  Future<void> save(StoredExploreContext value) async {
    saveCalls += 1;
    lastSaved = value;
  }
}

/// An explore-session store that loads instantly with a seeded session.
class InstantExploreSessionStore extends ExploreSessionStore {
  InstantExploreSessionStore({StoredExploreSession? initial})
    : _current = initial;

  StoredExploreSession? _current;
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<StoredExploreSession?> load() async => _current;

  @override
  Future<void> save(StoredExploreSession value) async {
    saveCalls += 1;
    _current = value;
  }

  @override
  Future<void> clear() async {
    clearCalls += 1;
    _current = null;
  }
}

/// A game-progress store that loads instantly with a seeded state.
class InstantGameProgressStore extends GameProgressStore {
  InstantGameProgressStore({this.state});

  final GameProgressState? state;
  int saveCalls = 0;
  GameProgressState? lastSaved;

  @override
  Future<GameProgressState?> load() async => state;

  @override
  Future<void> save(GameProgressState value) async {
    saveCalls += 1;
    lastSaved = value;
  }
}

/// Fixed weather so explore prompts and hero strips are deterministic.
class FakeForecastClient extends OpenMeteoForecastClient {
  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    return WeatherSnapshot(
      fetchedAt: shellTestNow(),
      temperatureC: 18,
      weatherCode: 61,
      timezone: 'America/Los_Angeles',
      utcOffsetSeconds: -25200,
    );
  }
}

/// Returns no cities; tests that need results should subclass.
class FakeGeocodingClient extends OpenMeteoGeocodingClient {
  @override
  Future<List<GeocodedCity>> searchCities(
    String query, {
    int count = 8,
    String language = 'en',
  }) async => const [];
}

/// Resolves nothing, exercising the "Your area" fallback path.
class FakeReverseGeocodingClient extends ReverseGeocodingClient {
  @override
  Future<ReverseGeocodedPlace?> lookup({
    required double latitude,
    required double longitude,
  }) async => null;
}

/// Replays scripted responses and records every prompt.
///
/// Prompts are logged in [promptLog], which survives the session's
/// failed-turn history rollback. Turns beyond the scripted list answer with
/// a fresh valid surface.
class ScriptedModelClient extends ModelClient {
  ScriptedModelClient({
    required super.systemPrompt,
    this.responses = const [],
  });

  final List<String> responses;
  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final turn = _turn++;
    yield turn < responses.length
        ? responses[turn]
        : validSurfaceResponse('auto-$turn');
  }

  @override
  void dispose() {}
}

/// A minimal valid array-in-one-fence A2UI response.
String validSurfaceResponse(String surfaceId) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"Text","text":"ok"}]}}
]
```
''';
}

/// A rooted surface that fails catalog validation.
String invalidSurfaceResponse(String surfaceId) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"NotARealWidget"}]}}
]
```
''';
}

DateTime shellTestNow() => DateTime.parse('2026-06-27T09:00:00Z');

/// Deterministic walk/drive/transit routes for the directions card.
class FakeDirectionsClient implements DirectionsClient {
  int fetchCount = 0;
  final requestedModes = <DirectionsTravelMode>[];

  @override
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  }) async {
    fetchCount++;
    requestedModes.add(mode);
    return DirectionsRoute(
      mode: mode,
      durationMinutes: switch (mode) {
        DirectionsTravelMode.walk => 18,
        DirectionsTravelMode.drive => 7,
        DirectionsTravelMode.transit => 11,
      },
      distanceMeters: 1500,
      fare: mode == DirectionsTravelMode.transit ? r'$2.60' : '',
      overviewPoints: [origin, destination],
    );
  }

  @override
  void close() {}
}

/// A location gateway that always resolves to [fixPosition], so recenter and
/// tracking flows run without platform channels.
class FakeShellLocationGateway implements UserLocationGateway {
  FakeShellLocationGateway({
    double latitude = 37.87,
    double longitude = -122.27,
  }) : fixPosition = Position(
         latitude: latitude,
         longitude: longitude,
         timestamp: shellTestNow(),
         accuracy: 12,
         altitude: 0,
         altitudeAccuracy: 0,
         heading: 0,
         headingAccuracy: 0,
         speed: 0,
         speedAccuracy: 0,
       );

  final Position fixPosition;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) async => fixPosition;

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) => Stream.value(fixPosition);
}

class FakeTransitRouteClient implements TransitRouteClient {
  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    final depart = departureTime ?? shellTestNow();
    final arrive = depart.add(const Duration(minutes: 12));
    return GoogleRoutesTransitJourney(
      from: originName,
      to: destinationName,
      departClock: _clock(depart),
      arriveClock: _clock(arrive),
      durationMinutes: 12,
      changes: 0,
      fare: r'$2.75',
      departureDateTime: depart,
      arrivalDateTime: arrive,
      legs: [
        GoogleRoutesTransitLeg.ride(
          durationMinutes: 12,
          lineId: 'regional-transit',
          from: originName,
          to: destinationName,
        ),
      ],
    );
  }

  @override
  void close() {}
}

String _clock(DateTime time) {
  return '${time.hour}:${time.minute.toString().padLeft(2, '0')}';
}

LocationSnapshot locationSnapshotNear4thAndKing() {
  final capturedAt = DateTime(2026, 6, 26, 9);
  const coordinate = LocationCoordinate(latitude: 37.7751, longitude: -122.393);

  return LocationSnapshot.available(
    capturedAt: capturedAt,
    fix: UserLocationFix(
      coordinate: coordinate,
      accuracyMeters: 20,
      timestamp: capturedAt,
    ),
    nearestStop: nearestBayAreaTransitStop(coordinate),
  );
}

/// A fix in central London: located, but with no Bay Area stop in range.
LocationSnapshot locationSnapshotInLondon() {
  final capturedAt = DateTime(2026, 6, 26, 9);
  const coordinate = LocationCoordinate(latitude: 51.5074, longitude: -0.1278);

  return LocationSnapshot.available(
    capturedAt: capturedAt,
    fix: UserLocationFix(
      coordinate: coordinate,
      accuracyMeters: 20,
      timestamp: capturedAt,
    ),
    nearestStop: nearestBayAreaTransitStop(coordinate),
  );
}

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

Future<void> pumpUntilShell(
  WidgetTester tester,
  bool Function() condition, {
  int maxPumps = 40,
}) async {
  for (var attempts = 0; attempts < maxPumps; attempts++) {
    if (condition()) return;
    await tester.pump(const Duration(milliseconds: 16));
  }

  fail('Condition was not met before the pump limit.');
}

Future<void> raiseSheet(WidgetTester tester, {double by = 260}) async {
  await tester.drag(
    find.byKey(const ValueKey('transit-sheet-drag-handle')),
    Offset(0, -by),
  );
  // Step the snap animation through to rest; pumpAndSettle is off the table
  // because shell chrome hosts repeating shimmer/pulse animations.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder idleAction(String actionKey) {
  return find.byKey(ValueKey('idle-action-$actionKey'));
}

Finder searchSuggestion(String actionKey) {
  return find.byKey(ValueKey('search-suggestion-$actionKey'));
}

Future<void> tapIdleAction(WidgetTester tester, String actionKey) async {
  final action = idleAction(actionKey);
  await raiseSheet(tester);
  await tester.ensureVisible(action);
  await tester.pump();
  await tester.tap(action);
}
