import 'dart:async';

import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell_page.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

/// Shared harness for pumping the map-first shell with injected fakes.
class ShellHarness {
  ShellHarness({
    LocationSnapshot? location,
    List<ItineraryStop> stops = const [],
    List<String> transitResponses = const [],
    List<String> exploreResponses = const [],
  }) : locationController = UserLocationController() {
    if (location != null) locationController.value = location;
    store = InstantItineraryStore(stops: stops);
    page = BayHopShellPage(
      itineraryStore: store,
      locationController: locationController,
      transitPlanner: SavedItineraryTransitPlanner(
        client: FakeTransitRouteClient(),
      ),
      currentTime: shellTestNow,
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
  late final BayHopShellPage page;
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

DateTime shellTestNow() => DateTime.parse('2026-06-27T09:00:00Z');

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
