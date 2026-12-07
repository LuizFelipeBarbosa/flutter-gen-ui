import 'dart:async';
import 'dart:convert';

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
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/testing.dart';

DateTime testNow() => DateTime.parse('2026-06-27T09:00:00Z');

MockClient unexpectedHttpClient([String label = 'HTTP']) => MockClient(
  (_) async => throw StateError('Unexpected $label request.'),
);

String a2uiResponse(
  String surfaceId,
  List<Map<String, Object?>> components, {
  String catalogId = basicCatalogId,
}) =>
    '```json\n${jsonEncode([
      {
        'version': 'v0.9',
        'createSurface': {
          'surfaceId': surfaceId,
          'catalogId': catalogId,
          'sendDataModel': true,
        },
      },
      {
        'version': 'v0.9',
        'updateComponents': {'surfaceId': surfaceId, 'components': components},
      },
    ])}\n```\n';

String validSurfaceResponse(String id) => a2uiResponse(id, const [
  {'id': 'root', 'component': 'Text', 'text': 'ok'},
]);

String invalidSurfaceResponse(String id) => a2uiResponse(id, const [
  {'id': 'root', 'component': 'NotARealWidget'},
]);

Future<void> pumpApp(WidgetTester tester, Widget child) =>
    tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

Future<void> pumpUntil(
  WidgetTester tester,
  bool Function() cond, {
  int maxPumps = 40,
}) async {
  for (var i = 0; i < maxPumps; i++) {
    if (cond()) return;
    await tester.pump(const Duration(milliseconds: 16));
  }
  fail('Condition was not met before the pump limit.');
}

/// Replays scripted responses (or errors) and records every prompt sent.
class ScriptedModelClient extends ModelClient {
  ScriptedModelClient({
    required super.systemPrompt,
    this.responses = const [],
    this.onGenerate,
  });

  final List<String> responses;
  final Stream<String> Function(int turn, String prompt)? onGenerate;
  final List<String> promptLog = [];
  int _turn = 0;

  @override
  Stream<String> generateResponse() {
    final prompt = history.last.text;
    promptLog.add(prompt);
    final turn = _turn++;
    if (onGenerate != null) return onGenerate!(turn, prompt);
    return Stream.value(
      turn < responses.length
          ? responses[turn]
          : validSurfaceResponse('auto-$turn'),
    );
  }
}

class FakePlacesClient extends GooglePlacesClient {
  FakePlacesClient({
    this.results = const [],
    this.onSearchText,
    this.onSearchNearby,
  }) : super(apiKey: 'test-key', httpClient: unexpectedHttpClient('Places'));

  final List<PlaceResult> results;
  final Future<List<PlaceResult>> Function(String query)? onSearchText;
  final Future<List<PlaceResult>> Function()? onSearchNearby;
  final List<String> queries = [];

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    queries.add(query);
    return onSearchText != null ? onSearchText!(query) : results;
  }

  @override
  Future<List<PlaceResult>> searchNearby({
    required double latitude,
    required double longitude,
    required double radiusMeters,
    int maxResultCount = 10,
    List<String> includedTypes = const [],
    List<String> excludedTypes = const [],
    NearbyRankPreference? rankPreference,
    String? languageCode,
    String? regionCode,
  }) async => onSearchNearby != null ? onSearchNearby!() : results;
}

class FakeLiveDeparturesClient extends LiveDeparturesClient {
  FakeLiveDeparturesClient({this.onFetch})
    : super(httpClient: unexpectedHttpClient('Departures'));

  final Future<LiveDepartureBoard> Function(LiveDeparturesRequest)? onFetch;

  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) async {
    if (onFetch != null) return onFetch!(request);
    return const LiveDepartureBoard(
      station: 'Embarcadero',
      departures: [
        LiveDeparture(line: 'bart-red', destination: 'Richmond', minutes: 4),
      ],
    );
  }
}

class FakeForecastClient extends OpenMeteoForecastClient {
  FakeForecastClient({this.snapshot, this.onFetch})
    : super(httpClient: unexpectedHttpClient('Forecast'));

  final WeatherSnapshot? snapshot;
  final Future<WeatherSnapshot> Function(double lat, double lng)? onFetch;
  int fetchCount = 0;

  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    fetchCount++;
    if (onFetch != null) return onFetch!(latitude, longitude);
    return snapshot ??
        WeatherSnapshot(
          fetchedAt: testNow(),
          temperatureC: 18,
          weatherCode: 61,
          timezone: 'America/Los_Angeles',
          utcOffsetSeconds: -25200,
        );
  }
}

class FakeGeocodingClient extends OpenMeteoGeocodingClient {
  FakeGeocodingClient({this.results = const [], this.onSearch})
    : super(httpClient: unexpectedHttpClient('Geocoding'));

  final List<GeocodedCity> results;
  final Future<List<GeocodedCity>> Function(String query)? onSearch;
  final List<String> queries = [];

  @override
  Future<List<GeocodedCity>> searchCities(
    String query, {
    int count = 8,
    String language = 'en',
  }) async {
    queries.add(query);
    return onSearch != null ? onSearch!(query) : results;
  }
}

class FakeReverseGeocodingClient extends ReverseGeocodingClient {
  FakeReverseGeocodingClient({this.place, this.onLookup})
    : super(httpClient: unexpectedHttpClient('ReverseGeocoding'));

  final ReverseGeocodedPlace? place;
  final Future<ReverseGeocodedPlace?> Function(double lat, double lng)?
  onLookup;

  @override
  Future<ReverseGeocodedPlace?> lookup({
    required double latitude,
    required double longitude,
  }) async => onLookup != null ? onLookup!(latitude, longitude) : place;
}

class FakeDirectionsClient implements DirectionsClient {
  FakeDirectionsClient({this.onFetch});

  final Future<DirectionsRoute> Function(
    LocationCoordinate origin,
    LocationCoordinate destination,
    DirectionsTravelMode mode,
  )?
  onFetch;
  int fetchCount = 0;
  final List<DirectionsTravelMode> requestedModes = [];

  @override
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  }) async {
    fetchCount++;
    requestedModes.add(mode);
    if (onFetch != null) return onFetch!(origin, destination, mode);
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

class FakeTransitRouteClient implements TransitRouteClient {
  FakeTransitRouteClient({this.onFetch});

  final Future<GoogleRoutesTransitJourney> Function(
    LocationCoordinate origin,
    LocationCoordinate destination,
    DateTime? departureTime,
    String originName,
    String destinationName,
  )?
  onFetch;

  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    if (onFetch != null) {
      return onFetch!(
        origin,
        destination,
        departureTime,
        originName,
        destinationName,
      );
    }
    final depart = departureTime ?? testNow();
    final arrive = depart.add(const Duration(minutes: 12));
    String clock(DateTime t) =>
        '${t.hour}:${t.minute.toString().padLeft(2, '0')}';
    return GoogleRoutesTransitJourney(
      from: originName,
      to: destinationName,
      departClock: clock(depart),
      arriveClock: clock(arrive),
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

class FakeLocationGateway implements UserLocationGateway {
  FakeLocationGateway({
    double latitude = 37.87,
    double longitude = -122.27,
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
    this.requestedPermission = LocationPermission.whileInUse,
    this.lastKnown,
    this.onGetCurrentPosition,
    this.onStream,
    this.onPreflight,
  }) : fixPosition = fakePosition(latitude, longitude);

  final Position fixPosition;
  bool serviceEnabled;
  LocationPermission permission;
  LocationPermission requestedPermission;
  Position? lastKnown;
  final Future<Position> Function()? onGetCurrentPosition;
  final Stream<Position> Function()? onStream;
  final Future<void> Function()? onPreflight;

  @override
  Future<bool> isLocationServiceEnabled() async {
    if (onPreflight != null) await onPreflight!();
    return serviceEnabled;
  }

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => requestedPermission;

  @override
  Future<Position?> getLastKnownPosition() async => lastKnown;

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) => onGetCurrentPosition != null
      ? onGetCurrentPosition!()
      : Future.value(fixPosition);

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) => onStream != null ? onStream!() : Stream.value(fixPosition);
}

Position fakePosition(double lat, double lng, {DateTime? timestamp}) =>
    Position(
      latitude: lat,
      longitude: lng,
      timestamp: timestamp ?? testNow(),
      accuracy: 12,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

class InstantItineraryStore extends ItineraryStore {
  InstantItineraryStore({this.stops = const []});
  final List<ItineraryStop> stops;
  int saveCalls = 0;

  @override
  Future<List<ItineraryStop>> load() async => stops;

  @override
  Future<void> save(List<ItineraryStop> stops) async => saveCalls++;
}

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
    saveCalls++;
    lastSaved = value;
  }
}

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
    saveCalls++;
    _current = value;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    _current = null;
  }
}

class InstantGameProgressStore extends GameProgressStore {
  InstantGameProgressStore({this.state});
  final GameProgressState? state;
  int saveCalls = 0;
  GameProgressState? lastSaved;

  @override
  Future<GameProgressState?> load() async => state;

  @override
  Future<void> save(GameProgressState value) async {
    saveCalls++;
    lastSaved = value;
  }
}

class FakeSurfaceContext implements SurfaceContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
