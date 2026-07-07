import 'package:bayhop/explore/explore_transit_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransitRoutePreview', () {
    testWidgets('renders labels and Unknown for missing facts', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          TransitRoutePreview(
            originLabel: 'Home',
            destinationLabel: 'Ferry Building',
            modes: const ['bus', 'walk'],
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Ferry Building'), findsOneWidget);
      expect(find.text('Estimated'), findsOneWidget);
      expect(find.text('Travel time: Unknown'), findsOneWidget);
      expect(find.text('Transfers: Unknown'), findsOneWidget);
      expect(find.text('Walking: Unknown'), findsOneWidget);
      expect(find.text('Fare: Unknown'), findsOneWidget);
      expect(find.text('Service alerts: Unknown'), findsOneWidget);
      expect(find.text('Bus'), findsOneWidget);
      expect(find.text('Walk'), findsOneWidget);
    });

    testWidgets('grounds against places and routes when both resolve', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          TransitRoutePreview(
            originLabel: 'Home',
            destinationLabel: 'Ferry Building',
            destinationQuery: 'Ferry Building San Francisco',
            placesClient: _FakeDestinationPlacesClient(),
            routeClient: _ScriptedRouteClient(),
            originProvider: () =>
                const LocationCoordinate(latitude: 37.77, longitude: -122.41),
            now: () => DateTime.utc(2026, 7, 4, 9),
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Live'), findsOneWidget);
      expect(find.text('Travel time: 42 min'), findsOneWidget);
      expect(find.text('Transfers: 1 transfer'), findsOneWidget);
      expect(find.text(r'Fare: $2.75'), findsOneWidget);
    });

    testWidgets('keeps Unknown facts when the route client throws', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          TransitRoutePreview(
            originLabel: 'Home',
            destinationLabel: 'Ferry Building',
            destinationQuery: 'Ferry Building San Francisco',
            placesClient: _FakeDestinationPlacesClient(),
            routeClient: _ThrowingRouteClient(),
            originProvider: () =>
                const LocationCoordinate(latitude: 37.77, longitude: -122.41),
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Travel time: Unknown'), findsOneWidget);
      expect(find.text('Transfers: Unknown'), findsOneWidget);
      expect(find.text('Estimated'), findsOneWidget);
    });

    testWidgets('start navigation dispatches origin, destination, and place', (
      tester,
    ) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          TransitRoutePreview(
            originLabel: 'Home',
            destinationLabel: 'Ferry Building',
            destinationQuery: 'Ferry Building San Francisco',
            placesClient: _FakeDestinationPlacesClient(),
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Start navigation'));

      expect(actionName, 'start_navigation');
      expect(actionContext?['originLabel'], 'Home');
      expect(actionContext?['destinationLabel'], 'Ferry Building');
      expect(
        actionContext?['destinationQuery'],
        'Ferry Building San Francisco',
      );
      expect(actionContext?['latitude'], 37.7955);
      expect(actionContext?['longitude'], -122.3937);
      expect(actionContext?['place'], isA<Map<String, Object?>>());
    });
  });

  group('GeneratedItineraryTimeline', () {
    testWidgets('renders stops with discs and transit leg labels', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          GeneratedItineraryTimeline(
            title: 'Oakland afternoon',
            stops: _stops,
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Oakland afternoon'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.byIcon(Icons.restaurant_rounded), findsOneWidget);
      expect(find.byIcon(Icons.local_cafe_rounded), findsOneWidget);
      expect(find.text('transit: BART 12 min'), findsOneWidget);
      expect(find.text('transit: Unknown'), findsOneWidget);
    });

    testWidgets('shows an enriched photo thumbnail from a placeQuery stop', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          GeneratedItineraryTimeline(
            title: 'Oakland afternoon',
            stops: _stops,
            placesClient: _FakeStopPlacesClient(),
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final image = tester.widget<Image>(imageFinder);
      // Decode-sized images wrap their provider in a ResizeImage.
      final provider = (image.image as ResizeImage).imageProvider;
      expect((provider as NetworkImage).url, contains('/media'));
    });

    testWidgets('per-stop add dispatches an ItineraryStop.fromAction payload', (
      tester,
    ) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          GeneratedItineraryTimeline(
            title: 'Oakland afternoon',
            stops: _stops,
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byIcon(Icons.add_rounded).first);

      expect(actionName, 'add_itinerary_stop');
      expect(actionContext, isNotNull);

      final stop = ItineraryStop.fromAction(actionContext!, localId: 'x');
      expect(stop.title, _stops.first.title);
      expect(stop.category, _stops.first.category);
      expect(stop.durationMinutes, _stops.first.durationMinutes);
    });

    testWidgets('add all dispatches every stop context', (tester) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          GeneratedItineraryTimeline(
            title: 'Oakland afternoon',
            stops: _stops,
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Add all stops'));

      expect(actionName, 'add_itinerary_stops');
      expect(actionContext?['stops'], hasLength(_stops.length));
    });

    testWidgets('start navigation dispatches title and every stop context', (
      tester,
    ) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          GeneratedItineraryTimeline(
            title: 'Oakland afternoon',
            stops: _stops,
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Start navigation'));

      expect(actionName, 'start_navigation');
      expect(actionContext?['title'], 'Oakland afternoon');
      expect(actionContext?['stops'], hasLength(_stops.length));
    });

    testWidgets('shows the saved state when the itinerary already has a stop', (
      tester,
    ) async {
      final controller = ItineraryController()
        ..addStop(const ItineraryStop(localId: 'seed', title: 'Ferry ride'));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ItineraryScope(
              controller: controller,
              child: GeneratedItineraryTimeline(
                title: 'Oakland afternoon',
                stops: _stops,
                onAction: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsNWidgets(2));
    });
  });
}

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

final _stops = [
  const GeneratedItineraryStop(
    title: 'Ferry ride',
    category: 'Transit',
    durationMinutes: 20,
  ),
  const GeneratedItineraryStop(
    title: 'Namu Stonepot',
    category: 'Food',
    durationMinutes: 45,
    kind: GeneratedItineraryStopKind.food,
    transitLegLabel: 'BART 12 min',
    placeQuery: 'Namu Stonepot Oakland',
  ),
  const GeneratedItineraryStop(
    title: 'Blue Bottle Coffee',
    category: 'Coffee',
    durationMinutes: 25,
    kind: GeneratedItineraryStopKind.rest,
  ),
];

class _FakeDestinationPlacesClient extends GooglePlacesClient {
  _FakeDestinationPlacesClient() : super(apiKey: 'test-key');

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
    return const [
      PlaceResult(
        id: 'ferry-building',
        displayName: 'Ferry Building',
        formattedAddress: '1 Ferry Building, San Francisco, CA',
        latitude: 37.7955,
        longitude: -122.3937,
      ),
    ];
  }
}

class _FakeStopPlacesClient extends GooglePlacesClient {
  _FakeStopPlacesClient() : super(apiKey: 'test-key');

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
    if (query != 'Namu Stonepot Oakland') return const [];
    return const [
      PlaceResult(
        id: 'namu-stonepot',
        displayName: 'Namu Stonepot',
        formattedAddress: '345 14th St, Oakland, CA',
        latitude: 37.803,
        longitude: -122.271,
        photos: [
          PlacePhoto(name: 'places/namu-stonepot/photos/photo-1'),
        ],
      ),
    ];
  }
}

class _ScriptedRouteClient implements TransitRouteClient {
  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    return GoogleRoutesTransitJourney(
      from: originName,
      to: destinationName,
      departClock: '9:00',
      arriveClock: '9:42',
      durationMinutes: 42,
      changes: 1,
      fare: r'$2.75',
      legs: const [],
    );
  }

  @override
  void close() {}
}

class _ThrowingRouteClient implements TransitRouteClient {
  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    throw const GoogleRoutesTransitException('Google Routes unavailable');
  }

  @override
  void close() {}
}
