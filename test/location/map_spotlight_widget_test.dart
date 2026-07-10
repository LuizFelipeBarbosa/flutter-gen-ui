import 'package:bayhop/location/location.dart';
import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('resolved pins publish model markers and focus exactly once', (
    tester,
  ) async {
    final placesClient = _ScriptedPlacesClient({
      'Ferry Building, San Francisco': () async => const [
        PlaceResult(
          id: 'ferry-building',
          displayName: 'Ferry Building',
          latitude: 37.7955,
          longitude: -122.3937,
        ),
      ],
      'Exploratorium, San Francisco': () async => const [
        PlaceResult(
          id: 'exploratorium',
          displayName: 'Exploratorium',
          latitude: 37.8008,
          longitude: -122.3989,
        ),
      ],
    });
    final overlayController = MapPlaceOverlayController();
    final focusController = MapFocusController();
    addTearDown(placesClient.close);
    addTearDown(overlayController.dispose);
    addTearDown(focusController.dispose);

    await tester.pumpWidget(
      _testApp(
        placesClient: placesClient,
        overlayController: overlayController,
        focusController: focusController,
        pins: const [
          MapSpotlightPin(
            label: 'Ferry stop',
            placeQuery: 'Ferry Building, San Francisco',
          ),
          MapSpotlightPin(
            label: 'Science stop',
            placeQuery: 'Exploratorium, San Francisco',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(overlayController.modelAnnotationMarkers, hasLength(2));
    expect(
      overlayController.modelAnnotationMarkers.map((marker) => marker.kind),
      everyElement(MapPlaceMarkerKind.modelAnnotation),
    );
    expect(
      overlayController.modelAnnotationMarkers.map((marker) => marker.label),
      ['Ferry stop', 'Science stop'],
    );
    expect(
      overlayController.modelAnnotationMarkers.first.coordinate.latitude,
      37.7955,
    );
    expect(
      overlayController.modelAnnotationMarkers.first.coordinate.longitude,
      -122.3937,
    );

    final firstFocus = focusController.value;
    expect(firstFocus, isNotNull);
    expect(firstFocus!.target.latitude, closeTo(37.79815, 0.000001));
    expect(firstFocus.target.longitude, closeTo(-122.3963, 0.000001));
    expect(firstFocus.zoom, 13);

    await tester.pump();

    expect(focusController.value?.id, firstFocus.id);
    expect(placesClient.queries, hasLength(2));
  });

  testWidgets('unresolved and throwing queries stay listed without map state', (
    tester,
  ) async {
    final placesClient = _ScriptedPlacesClient({
      'Missing Place, Lisbon': () async => const [],
      'Broken Place, Lisbon': () async => throw StateError('lookup failed'),
    });
    final overlayController = MapPlaceOverlayController();
    final focusController = MapFocusController();
    addTearDown(placesClient.close);
    addTearDown(overlayController.dispose);
    addTearDown(focusController.dispose);

    await tester.pumpWidget(
      _testApp(
        placesClient: placesClient,
        overlayController: overlayController,
        focusController: focusController,
        pins: const [
          MapSpotlightPin(
            label: 'Missing Place',
            placeQuery: 'Missing Place, Lisbon',
          ),
          MapSpotlightPin(
            label: 'Broken Place',
            placeQuery: 'Broken Place, Lisbon',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(overlayController.modelAnnotationMarkers, isEmpty);
    expect(focusController.value, isNull);
    expect(find.text('Missing Place'), findsOneWidget);
    expect(find.text('Broken Place'), findsOneWidget);
    expect(find.text('not found on map'), findsNWidgets(2));
    expect(_rowOpacity(tester, 0), 0.5);
    expect(_rowOpacity(tester, 1), 0.5);
  });

  testWidgets('mixed results publish only valid resolved pins', (tester) async {
    final placesClient = _ScriptedPlacesClient({
      'Found Place, Lisbon': () async => const [
        PlaceResult(
          id: 'found-place',
          displayName: 'Places name is not used',
          latitude: 38.7139,
          longitude: -9.1335,
        ),
      ],
      'Missing Place, Lisbon': () async => const [],
      'Invalid Place, Lisbon': () async => const [
        PlaceResult(
          id: 'invalid-place',
          displayName: 'Invalid Place',
          latitude: 95,
          longitude: -9.14,
        ),
      ],
    });
    final overlayController = MapPlaceOverlayController();
    final focusController = MapFocusController();
    addTearDown(placesClient.close);
    addTearDown(overlayController.dispose);
    addTearDown(focusController.dispose);

    await tester.pumpWidget(
      _testApp(
        placesClient: placesClient,
        overlayController: overlayController,
        focusController: focusController,
        pins: const [
          MapSpotlightPin(
            label: 'Model-authored label',
            placeQuery: 'Found Place, Lisbon',
          ),
          MapSpotlightPin(
            label: 'Missing Place',
            placeQuery: 'Missing Place, Lisbon',
          ),
          MapSpotlightPin(
            label: 'Invalid Place',
            placeQuery: 'Invalid Place, Lisbon',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(overlayController.modelAnnotationMarkers, hasLength(1));
    expect(
      overlayController.modelAnnotationMarkers.single.label,
      'Model-authored label',
    );
    expect(find.text('Model-authored label'), findsOneWidget);
    expect(find.text('Missing Place'), findsOneWidget);
    expect(find.text('Invalid Place'), findsOneWidget);
    expect(find.text('not found on map'), findsNWidgets(2));
    expect(_rowOpacity(tester, 0), 1);
    expect(_rowOpacity(tester, 1), 0.5);
    expect(_rowOpacity(tester, 2), 0.5);
  });
}

double _rowOpacity(WidgetTester tester, int index) {
  final opacity = find.descendant(
    of: find.byKey(ValueKey('map-spotlight-pin-$index')),
    matching: find.byType(Opacity),
  );
  return tester.widget<Opacity>(opacity).opacity;
}

Widget _testApp({
  required _ScriptedPlacesClient placesClient,
  required MapPlaceOverlayController overlayController,
  required MapFocusController focusController,
  required List<MapSpotlightPin> pins,
}) {
  return MaterialApp(
    home: MapFocusScope(
      controller: focusController,
      child: MapPlaceOverlayScope(
        controller: overlayController,
        child: Scaffold(
          body: MapSpotlight(
            title: 'Map picks',
            pins: pins,
            client: placesClient,
          ),
        ),
      ),
    ),
  );
}

class _ScriptedPlacesClient extends GooglePlacesClient {
  _ScriptedPlacesClient(this.scripts) : super(apiKey: 'test-key');

  final Map<String, Future<List<PlaceResult>> Function()> scripts;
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
  }) {
    queries.add(query);
    return scripts[query]?.call() ?? Future.value(const []);
  }
}
