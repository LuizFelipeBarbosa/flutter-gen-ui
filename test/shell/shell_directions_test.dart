import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell/map_recenter_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  LocationSnapshot fix() => LocationSnapshot.available(
    capturedAt: testNow(),
    fix: UserLocationFix(
      coordinate: const LocationCoordinate(latitude: 37.87, longitude: -122.27),
      accuracyMeters: 12,
      timestamp: testNow(),
    ),
    nearestStop: null,
  );

  const ferryStop = ItineraryStop(
    localId: 'stop-1',
    title: 'Ferry Building',
    address: 'San Francisco, CA',
    latitude: 37.7955,
    longitude: -122.3937,
  );

  testWidgets('recenter toggles follow mode on and off', (tester) async {
    final h = ShellHarness(
      location: fix(),
      locationGateway: FakeLocationGateway(),
    );
    addTearDown(h.dispose);
    await h.pump(tester);

    bool active() => tester
        .widget<MapRecenterButton>(find.byType(MapRecenterButton))
        .isActive;
    expect(active(), isFalse);

    await tester.tap(find.byKey(const ValueKey('map-recenter-button')));
    await tester.pump();
    await tester.pump();
    expect(active(), isTrue);

    await tester.tap(find.byKey(const ValueKey('map-recenter-button')));
    await tester.pump();
    expect(active(), isFalse);
  });

  testWidgets(
    'itinerary directions open, draw route, close, and hand off to Explore',
    (tester) async {
      final h = ShellHarness(location: fix(), stops: const [ferryStop]);
      addTearDown(h.dispose);
      await h.pump(tester);

      Future<void> openDirections() async {
        await tester.tap(find.byType(ItineraryBadge));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byTooltip('Directions'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await openDirections();
      expect(find.byType(DirectionsSheetContent), findsOneWidget);
      expect(h.directionsClient.fetchCount, 3);
      expect(find.text('11 min'), findsOneWidget);
      expect(find.textContaining(r'$2.60'), findsOneWidget);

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

      await openDirections();
      await tester.tap(find.byKey(const ValueKey('directions-ask-bayhop')));
      await pumpUntil(
        tester,
        () => h.exploreModel.promptLog.any(
          (p) => p.contains('Tell me about Ferry Building in San Francisco'),
        ),
      );
      await tester.pump();
      expect(find.byType(DirectionsSheetContent), findsNothing);
      // Regression: _openExplore must fire 1 LLM turn (no extra auto-overview).
      expect(h.exploreModel.promptLog, hasLength(1));

      // Regression: searching in the floating bar while Directions is open
      // must close Directions so results aren't trapped behind it.
      await openDirections();
      expect(find.byType(DirectionsSheetContent), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('shell-search-field')),
        'Coffee in Mission',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump();
      expect(find.byType(DirectionsSheetContent), findsNothing);
    },
  );
}
