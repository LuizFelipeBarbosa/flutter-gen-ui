import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  group('TransitModeController', () {
    test(
      'sendMessage clears route overlay, preview flag, and search pins',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.placeOverlay.showSearchResults([_marker('p1')]);
        harness.controller.routeOverlay.value = const MapRouteOverlay(
          id: 'stale',
          segments: [],
          markers: [],
        );
        harness.controller.routePreviewUnavailable.value = true;

        harness.controller.sendMessage('Downtown Berkeley to SFO');
        await harness.pumpQueue();

        expect(harness.controller.routeOverlay.value, isNull);
        expect(harness.controller.routePreviewUnavailable.value, isFalse);
        expect(harness.placeOverlay.searchResultMarkers, isEmpty);
        expect(
          harness.modelClient.promptLog.single,
          contains('Request: Downtown Berkeley to SFO'),
        );
      },
    );

    test('journey selection publishes a route overlay for known stations', () {
      final harness = _Harness();
      addTearDown(harness.dispose);

      harness.controller.handleJourneySelected(
        _journey(from: 'Downtown Berkeley', to: 'SFO'),
      );

      expect(harness.controller.routeOverlay.value, isNotNull);
      expect(harness.controller.routePreviewUnavailable.value, isFalse);
    });

    test(
      'journey selection flags an unavailable preview for unknown stops',
      () {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.controller.handleJourneySelected(
          _journey(from: 'Atlantis Central', to: 'Narnia Junction'),
        );

        expect(harness.controller.routeOverlay.value, isNull);
        expect(harness.controller.routePreviewUnavailable.value, isTrue);
      },
    );

    test('routeSavedItinerary sends planner-backed facts', () async {
      final harness = _Harness(stops: _savedStops);
      addTearDown(harness.dispose);

      await harness.controller.routeSavedItinerary();
      await harness.pumpQueue();

      final routeRequest = transitRouteRequestFor(_savedStops)!;
      final prompt = harness.modelClient.promptLog.single;
      expect(prompt, contains('Request: $routeRequest'));
      expect(
        prompt,
        contains('Saved itinerary transit planner status: available'),
      );
      expect(prompt, contains('Ordered saved-itinerary planner facts JSON'));
      expect(prompt, contains('"component": "TransitItinerary"'));
      expect(prompt, contains('Render exactly one TransitItinerary'));
      expect(prompt, contains('copy the supplied component JSON exactly'));
    });

    test('routeSavedItinerary is a no-op with no stops', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      await harness.controller.routeSavedItinerary();
      await harness.pumpQueue();

      expect(harness.modelClient.promptLog, isEmpty);
    });

    test('journey selection upgrades to decoded geometry on success', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);
      harness.directionsClient.result = _decodedTransitRoute();

      final journey = _journey(from: 'Downtown Berkeley', to: 'SFO');
      harness.controller.handleJourneySelected(journey);

      // The synthesized overlay publishes immediately.
      final synthesized = harness.controller.routeOverlay.value;
      expect(synthesized, isNotNull);

      await harness.pumpQueue();

      final upgraded = harness.controller.routeOverlay.value!;
      expect(upgraded, isNot(same(synthesized)));
      expect(upgraded.id, transitJourneyOverlayId(journey));
      expect(harness.directionsClient.fetchCount, 1);
      expect(
        harness.directionsClient.requestedModes,
        [DirectionsTravelMode.transit],
      );
      // The decoded step geometry replaced the stop-table path.
      expect(
        upgraded.segments.single.points.first.latitude,
        closeTo(38.5, 1e-9),
      );
    });

    test(
      'journey selection keeps the synthesized overlay on fetch failure',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);
        harness.directionsClient.result = const GoogleDirectionsException(
          'quota exceeded',
        );

        harness.controller.handleJourneySelected(
          _journey(from: 'Downtown Berkeley', to: 'SFO'),
        );
        final synthesized = harness.controller.routeOverlay.value;
        await harness.pumpQueue();

        expect(harness.controller.routeOverlay.value, same(synthesized));
        expect(harness.controller.routePreviewUnavailable.value, isFalse);
      },
    );

    test(
      're-selecting a journey serves decoded geometry from the cache',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);
        harness.directionsClient.result = _decodedTransitRoute();

        final journey = _journey(from: 'Downtown Berkeley', to: 'SFO');
        harness.controller.handleJourneySelected(journey);
        await harness.pumpQueue();
        final upgraded = harness.controller.routeOverlay.value;

        harness.controller.handleJourneySelected(journey);
        await harness.pumpQueue();

        expect(harness.directionsClient.fetchCount, 1);
        expect(harness.controller.routeOverlay.value, same(upgraded));
      },
    );

    test(
      'walk selection publishes a provisional line, then walk geometry',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);
        harness.directionsClient.result = _decodedWalkRoute();

        harness.controller.handleRouteSelected(
          TransitRouteSelection(
            journey: _journey(from: 'Tartine Bakery', to: 'Dolores Park'),
            mode: TransitRouteMode.walk,
            origin: const LocationCoordinate(
              latitude: 37.76132,
              longitude: -122.42405,
            ),
            destination: const LocationCoordinate(
              latitude: 37.75965,
              longitude: -122.42692,
            ),
          ),
        );

        // The provisional straight line publishes immediately, dashed.
        final provisional = harness.controller.routeOverlay.value!;
        expect(harness.controller.routePreviewUnavailable.value, isFalse);
        expect(provisional.id, endsWith(':walk'));
        expect(provisional.segments.single.dashed, isTrue);
        expect(provisional.segments.single.points, hasLength(2));

        await harness.pumpQueue();

        final upgraded = harness.controller.routeOverlay.value!;
        expect(upgraded.id, provisional.id);
        expect(harness.directionsClient.requestedModes, [
          DirectionsTravelMode.walk,
        ]);
        expect(upgraded.segments.single.dashed, isTrue);
        expect(upgraded.segments.single.points, hasLength(3));
      },
    );

    test(
      'coordinate-backed selections draw and upgrade for unknown names',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);
        harness.directionsClient.result = _decodedTransitRoute();

        harness.controller.handleRouteSelected(
          TransitRouteSelection(
            journey: _journey(from: 'Praca da Se', to: 'Beco do Batman'),
            origin: const LocationCoordinate(
              latitude: -23.5503,
              longitude: -46.6339,
            ),
            destination: const LocationCoordinate(
              latitude: -23.5588,
              longitude: -46.6889,
            ),
          ),
        );

        expect(harness.controller.routeOverlay.value, isNotNull);
        expect(harness.controller.routePreviewUnavailable.value, isFalse);

        await harness.pumpQueue();

        expect(harness.directionsClient.requestedModes, [
          DirectionsTravelMode.transit,
        ]);
      },
    );

    test(
      'journeys without drawable legs fall back to endpoint coordinates',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        // Known station names, but nothing synthesizable from the legs.
        harness.controller.handleJourneySelected(
          const TransitJourney(
            from: 'Downtown Berkeley',
            to: 'SFO',
            depart: '9:05',
            arrive: '10:03',
            duration: 58,
            changes: 0,
            fare: '',
            crowd: '',
            legs: [],
            recommended: false,
            tag: '',
          ),
        );

        expect(harness.controller.routeOverlay.value, isNotNull);
        expect(harness.controller.routePreviewUnavailable.value, isFalse);
        await harness.pumpQueue();
        // The upgrade fetch was attempted from name-resolved coordinates.
        expect(harness.directionsClient.fetchCount, 1);
      },
    );

    test('walk and drive selections of one hop cache separately', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);
      final journey = _journey(from: 'Tartine Bakery', to: 'Dolores Park');
      const origin = LocationCoordinate(
        latitude: 37.76132,
        longitude: -122.42405,
      );
      const destination = LocationCoordinate(
        latitude: 37.75965,
        longitude: -122.42692,
      );

      harness.directionsClient.result = _decodedWalkRoute();
      harness.controller.handleRouteSelected(
        TransitRouteSelection(
          journey: journey,
          mode: TransitRouteMode.walk,
          origin: origin,
          destination: destination,
        ),
      );
      await harness.pumpQueue();
      final walkId = harness.controller.routeOverlay.value!.id;

      harness.directionsClient.result = _decodedDriveRoute();
      harness.controller.handleRouteSelected(
        TransitRouteSelection(
          journey: journey,
          mode: TransitRouteMode.drive,
          origin: origin,
          destination: destination,
        ),
      );
      await harness.pumpQueue();
      final driveId = harness.controller.routeOverlay.value!.id;

      expect(harness.directionsClient.fetchCount, 2);
      expect(walkId, isNot(driveId));
      expect(
        harness.controller.routeOverlay.value!.segments.single.dashed,
        isFalse,
      );

      // Re-selecting walk serves the cache without a third fetch.
      harness.controller.handleRouteSelected(
        TransitRouteSelection(
          journey: journey,
          mode: TransitRouteMode.walk,
          origin: origin,
          destination: destination,
        ),
      );
      await harness.pumpQueue();
      expect(harness.directionsClient.fetchCount, 2);
      expect(harness.controller.routeOverlay.value!.id, walkId);
    });
  });
}

DirectionsRoute _decodedWalkRoute() {
  return const DirectionsRoute(
    mode: DirectionsTravelMode.walk,
    durationMinutes: 12,
    distanceMeters: 900,
    overviewPoints: [
      LocationCoordinate(latitude: 37.76132, longitude: -122.42405),
      LocationCoordinate(latitude: 37.7605, longitude: -122.4255),
      LocationCoordinate(latitude: 37.75965, longitude: -122.42692),
    ],
  );
}

DirectionsRoute _decodedDriveRoute() {
  return const DirectionsRoute(
    mode: DirectionsTravelMode.drive,
    durationMinutes: 5,
    distanceMeters: 2100,
    overviewPoints: [
      LocationCoordinate(latitude: 37.76132, longitude: -122.42405),
      LocationCoordinate(latitude: 37.75965, longitude: -122.42692),
    ],
  );
}

DirectionsRoute _decodedTransitRoute() {
  return const DirectionsRoute(
    mode: DirectionsTravelMode.transit,
    durationMinutes: 58,
    distanceMeters: 42000,
    overviewPoints: [
      LocationCoordinate(latitude: 38.5, longitude: -120.2),
      LocationCoordinate(latitude: 40.7, longitude: -120.95),
    ],
    steps: [
      DirectionsRouteStep(
        travelMode: 'TRANSIT',
        durationMinutes: 58,
        transitLineId: 'bart-red',
        departureStopName: 'Downtown Berkeley',
        arrivalStopName: 'SFO',
        points: [
          LocationCoordinate(latitude: 38.5, longitude: -120.2),
          LocationCoordinate(latitude: 40.7, longitude: -120.95),
        ],
      ),
    ],
  );
}

const _savedStops = [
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
    latitude: 37.7857,
    longitude: -122.4011,
  ),
];

class _Harness {
  _Harness({List<ItineraryStop> stops = const []}) {
    itinerary = ItineraryController()..replaceAll(stops);
    controller = TransitModeController(
      locationListenable: location,
      itineraryController: itinerary,
      placeOverlayController: placeOverlay,
      transitPlanner: SavedItineraryTransitPlanner(
        client: _FakeTransitRouteClient(),
      ),
      directionsClient: directionsClient,
      currentTime: _testNow,
      modelClientBuilder: ({required systemPrompt}) {
        return modelClient = _PromptLogModelClient(systemPrompt: systemPrompt);
      },
    );
  }

  final ValueNotifier<LocationSnapshot> location = ValueNotifier(
    LocationSnapshot.idle(capturedAt: DateTime(2026, 6, 27, 9)),
  );
  final placeOverlay = MapPlaceOverlayController();
  final directionsClient = _FakeDirectionsClient();
  late final ItineraryController itinerary;
  late final TransitModeController controller;
  late final _PromptLogModelClient modelClient;

  /// Lets the session's queued turn run to completion.
  Future<void> pumpQueue() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() {
    controller.dispose();
    itinerary.dispose();
    placeOverlay.dispose();
    location.dispose();
  }
}

MapPlaceMarker _marker(String id) {
  return MapPlaceMarker(
    id: id,
    label: 'Place $id',
    coordinate: const LocationCoordinate(latitude: 37.78, longitude: -122.4),
    kind: MapPlaceMarkerKind.searchResult,
  );
}

DateTime _testNow() => DateTime.parse('2026-06-27T09:00:00Z');

TransitJourney _journey({required String from, required String to}) {
  return TransitJourney(
    from: from,
    to: to,
    depart: '9:05',
    arrive: '10:03',
    duration: 58,
    changes: 0,
    fare: '11.95',
    crowd: 'Some seats',
    recommended: true,
    tag: 'Direct',
    legs: [
      TransitLeg(
        type: TransitLegType.ride,
        line: 'bart-red',
        from: from,
        to: to,
        minutes: 58,
      ),
    ],
  );
}

class _PromptLogModelClient extends ModelClient {
  _PromptLogModelClient({required super.systemPrompt});

  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final id = 's${++_turn}';
    yield '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$id","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$id","components":[{"id":"root","component":"Text","text":"ok"}]}}
]
```
''';
  }

  @override
  void dispose() {}
}

/// Scripted directions client: throws until [result] holds a route (an
/// Exception result rethrows), mirroring the no-network test default.
class _FakeDirectionsClient implements DirectionsClient {
  Object result = const GoogleDirectionsException('not scripted');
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
    if (result case final Exception error) throw error;
    return result as DirectionsRoute;
  }

  @override
  void close() {}
}

class _FakeTransitRouteClient implements TransitRouteClient {
  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    final depart = departureTime ?? _testNow();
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
