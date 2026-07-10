import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell/map_recenter_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  testWidgets('recenter toggles follow mode on and off', (tester) async {
    final harness = ShellHarness(
      location: _availableSnapshot(),
      locationGateway: FakeShellLocationGateway(),
    );
    addTearDown(harness.dispose);
    await harness.pump(tester);

    expect(_recenterButton(tester).isActive, isFalse);

    await tester.tap(find.byKey(const ValueKey('map-recenter-button')));
    await tester.pump();
    await tester.pump();

    expect(_recenterButton(tester).isActive, isTrue);

    await tester.tap(find.byKey(const ValueKey('map-recenter-button')));
    await tester.pump();

    expect(_recenterButton(tester).isActive, isFalse);
  });

  testWidgets(
    'itinerary stop directions open the card, fetch all modes, and draw '
    'the route',
    (tester) async {
      final harness = ShellHarness(
        location: _availableSnapshot(),
        stops: const [
          ItineraryStop(
            localId: 'stop-1',
            title: 'Ferry Building',
            address: 'San Francisco, CA',
            latitude: 37.7955,
            longitude: -122.3937,
          ),
        ],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await tester.tap(find.byType(ItineraryBadge));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.byTooltip('Directions'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // The modal closed and the sheet now hosts the directions card.
      expect(find.byType(DirectionsSheetContent), findsOneWidget);
      expect(find.text('Ferry Building'), findsWidgets);
      expect(harness.directionsClient.fetchCount, 3);
      expect(find.text('11 min'), findsOneWidget);
      expect(find.textContaining(r'$2.60'), findsOneWidget);

      // The map draws the selected (transit) route.
      final map = tester.widget<GoogleMapBackground>(
        find.byType(GoogleMapBackground),
      );
      expect(
        map.routeOverlayListenable?.value?.id,
        startsWith('directions:transit'),
      );

      await tester.tap(find.byKey(const ValueKey('directions-close-button')));
      await tester.pump();

      expect(find.byType(DirectionsSheetContent), findsNothing);
      expect(map.routeOverlayListenable?.value, isNull);
    },
  );

  testWidgets('directions can hand the destination off to Explore', (
    tester,
  ) async {
    final harness = ShellHarness(
      location: _availableSnapshot(),
      stops: const [
        ItineraryStop(
          localId: 'stop-1',
          title: 'Ferry Building',
          address: 'San Francisco, CA',
          latitude: 37.7955,
          longitude: -122.3937,
        ),
      ],
    );
    addTearDown(harness.dispose);
    await harness.pump(tester);

    await tester.tap(find.byType(ItineraryBadge));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('Directions'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(DirectionsSheetContent), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('directions-ask-bayhop')),
    );
    await pumpUntilShell(
      tester,
      () => harness.exploreModel.promptLog.any(
        (prompt) => prompt.contains(
          'Tell me about Ferry Building in San Francisco',
        ),
      ),
    );

    expect(find.byType(DirectionsSheetContent), findsNothing);
    expect(
      harness.exploreModel.promptLog.any(
        (prompt) => prompt.contains(
          'Tell me about Ferry Building in San Francisco',
        ),
      ),
      isTrue,
    );
  });
}

MapRecenterButton _recenterButton(WidgetTester tester) {
  return tester.widget<MapRecenterButton>(find.byType(MapRecenterButton));
}

LocationSnapshot _availableSnapshot() {
  return LocationSnapshot.available(
    capturedAt: shellTestNow(),
    fix: UserLocationFix(
      coordinate: const LocationCoordinate(
        latitude: 37.87,
        longitude: -122.27,
      ),
      accuracyMeters: 12,
      timestamp: shellTestNow(),
    ),
    nearestStop: null,
  );
}
