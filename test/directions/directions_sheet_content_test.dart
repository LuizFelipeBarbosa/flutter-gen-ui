import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _origin = LocationCoordinate(latitude: 37.87, longitude: -122.27);
const _place = DirectionsPlace(
  label: 'Ferry Building',
  subtitle: 'The Embarcadero',
  coordinate: LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
);

void main() {
  testWidgets('shows the destination and skeletons while loading', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state(
      requests: {
        for (final mode in DirectionsTravelMode.values)
          mode: const DirectionsRequestState.loading(),
      },
    );

    await harness.pump(tester);

    expect(find.text('Ferry Building'), findsOneWidget);
    expect(find.text('The Embarcadero'), findsOneWidget);
    expect(find.byType(BayHopSkeletonBar), findsWidgets);
  });

  testWidgets('asks BayHop about the destination only when enabled', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state();

    await harness.pump(tester);

    const askBayHopKey = ValueKey('directions-ask-bayhop');
    expect(find.byKey(askBayHopKey), findsNothing);

    String? captured;
    await harness.pump(
      tester,
      onAskAbout: (label) => captured = label,
    );

    expect(find.byKey(askBayHopKey), findsOneWidget);
    expect(find.text('Ask BayHop'), findsOneWidget);

    await tester.tap(find.byKey(askBayHopKey));
    await tester.pump();

    expect(captured, 'Ferry Building');
  });

  testWidgets('renders duration, ETA line, and per-mode chips when loaded', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state(
      selectedMode: DirectionsTravelMode.drive,
      requests: {
        DirectionsTravelMode.walk: DirectionsRequestState.loaded(
          _route(DirectionsTravelMode.walk, minutes: 25),
        ),
        DirectionsTravelMode.drive: DirectionsRequestState.loaded(
          _route(DirectionsTravelMode.drive, minutes: 8),
        ),
        DirectionsTravelMode.transit: DirectionsRequestState.loaded(
          _route(DirectionsTravelMode.transit, minutes: 14),
        ),
      },
    );

    await harness.pump(tester);

    expect(find.text('8 min'), findsOneWidget);
    // 12:00 test clock + 8 minutes.
    expect(find.textContaining('arrive 12:08'), findsOneWidget);
    expect(find.textContaining('1.8 km'), findsOneWidget);
    expect(find.text('25 m'), findsOneWidget);
    expect(find.text('14 m'), findsOneWidget);
  });

  testWidgets('transit shows fare and the leg list', (tester) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state(
      requests: {
        DirectionsTravelMode.transit: DirectionsRequestState.loaded(
          _transitRoute(),
        ),
      },
    );

    await harness.pump(tester);

    expect(find.textContaining(r'$4.20'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(
      find.text('Downtown Berkeley → Embarcadero'),
      findsOneWidget,
    );
  });

  testWidgets('a failed mode shows its message and retries on tap', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state(
      requests: {
        DirectionsTravelMode.transit: const DirectionsRequestState.error(
          'No transit route found for this trip',
        ),
      },
    );

    await harness.pump(tester);

    expect(find.text('No transit route found for this trip'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('directions-retry-button')));
    await tester.pump();

    expect(harness.client.requested, [DirectionsTravelMode.transit]);
  });

  testWidgets('close button ends the directions session', (tester) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = _state(
      requests: {
        DirectionsTravelMode.transit: DirectionsRequestState.loaded(
          _route(DirectionsTravelMode.transit, minutes: 14),
        ),
      },
    );

    await harness.pump(tester);
    await tester.tap(find.byKey(const ValueKey('directions-close-button')));
    await tester.pump();

    expect(harness.controller.value, isNull);
    expect(find.text('Ferry Building'), findsNothing);
  });

  testWidgets('prompts for location when the card opened without a fix', (
    tester,
  ) async {
    final harness = _Harness();
    addTearDown(harness.dispose);
    harness.controller.value = const DirectionsState(
      destination: _place,
      selectedMode: DirectionsTravelMode.transit,
      requests: {},
    );

    await harness.pump(tester);

    expect(find.textContaining('Share it to see'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('directions-enable-location')),
    );
    await tester.pump();

    expect(harness.locationRequests, 1);
  });
}

DirectionsState _state({
  DirectionsTravelMode selectedMode = DirectionsTravelMode.transit,
  Map<DirectionsTravelMode, DirectionsRequestState> requests = const {},
}) {
  return DirectionsState(
    destination: _place,
    selectedMode: selectedMode,
    origin: _origin,
    requests: requests,
  );
}

DirectionsRoute _route(DirectionsTravelMode mode, {required int minutes}) {
  return DirectionsRoute(
    mode: mode,
    durationMinutes: minutes,
    distanceMeters: 1800,
    overviewPoints: const [
      _origin,
      LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
    ],
  );
}

DirectionsRoute _transitRoute() {
  return const DirectionsRoute(
    mode: DirectionsTravelMode.transit,
    durationMinutes: 26,
    distanceMeters: 18500,
    fare: r'$4.20',
    overviewPoints: [
      _origin,
      LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
    ],
    steps: [
      DirectionsRouteStep(
        travelMode: 'WALK',
        durationMinutes: 5,
        points: [
          _origin,
          LocationCoordinate(latitude: 37.871, longitude: -122.268),
        ],
      ),
      DirectionsRouteStep(
        travelMode: 'TRANSIT',
        durationMinutes: 20,
        transitLineId: 'bart-red',
        departureStopName: 'Downtown Berkeley',
        arrivalStopName: 'Embarcadero',
        departureStopLocation: LocationCoordinate(
          latitude: 37.871,
          longitude: -122.268,
        ),
        arrivalStopLocation: LocationCoordinate(
          latitude: 37.793,
          longitude: -122.397,
        ),
        points: [
          LocationCoordinate(latitude: 37.871, longitude: -122.268),
          LocationCoordinate(latitude: 37.793, longitude: -122.397),
        ],
      ),
    ],
  );
}

class _Harness {
  _Harness() {
    controller = DirectionsController(
      location: location,
      client: client,
      currentTime: _noon,
    );
  }

  final ValueNotifier<LocationSnapshot> location = ValueNotifier(
    LocationSnapshot.available(
      capturedAt: DateTime(2026, 6, 27, 12),
      fix: UserLocationFix(
        coordinate: _origin,
        accuracyMeters: 10,
        timestamp: DateTime(2026, 6, 27, 12),
      ),
      nearestStop: null,
    ),
  );
  final client = _RecordingDirectionsClient();
  late final DirectionsController controller;
  int locationRequests = 0;

  Future<void> pump(
    WidgetTester tester, {
    ValueChanged<String>? onAskAbout,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DirectionsSheetContent(
              controller: controller,
              onClose: controller.close,
              onAskAbout: onAskAbout,
              onRequestLocation: () async => locationRequests++,
              currentTime: _noon,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  void dispose() {
    controller.dispose();
    location.dispose();
  }
}

DateTime _noon() => DateTime(2026, 6, 27, 12);

class _RecordingDirectionsClient implements DirectionsClient {
  final requested = <DirectionsTravelMode>[];

  @override
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  }) async {
    requested.add(mode);
    return _route(mode, minutes: 9);
  }

  @override
  void close() {}
}
