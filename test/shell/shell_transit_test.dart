import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  group('shell transit mode', () {
    testWidgets('starter idle action sends its query', (tester) async {
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await tapIdleAction(tester, 'starter_route');
      await pumpUntilShell(
        tester,
        () => harness.transitModel.promptLog.isNotEmpty,
      );

      expect(
        harness.transitModel.promptLog.first,
        contains('Request: Downtown Berkeley to SFO, leave now'),
      );
    });

    testWidgets('degraded surface shows a regenerate banner', (tester) async {
      final invalidResponse = invalidSurfaceResponse('degraded');
      final harness = ShellHarness(
        transitResponses: [invalidResponse, invalidResponse],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await tapIdleAction(tester, 'starter_route');
      await pumpUntilShell(
        tester,
        () => harness.transitModel.promptLog.length >= 2,
      );
      await pumpUntilShell(
        tester,
        () => find
            .byKey(const ValueKey('genui-degraded-banner'))
            .evaluate()
            .isNotEmpty,
      );

      expect(
        find.byKey(const ValueKey('genui-degraded-banner')),
        findsOneWidget,
      );

      final regenerate = find.byKey(
        const ValueKey('genui-degraded-regenerate'),
      );
      await tester.ensureVisible(regenerate);
      await tester.pump();
      await tester.tap(regenerate);
      await pumpUntilShell(
        tester,
        () => harness.transitModel.promptLog.length >= 3,
      );

      expect(harness.transitModel.promptLog, hasLength(3));
    });

    testWidgets('prose-only response renders a plain answer card', (
      tester,
    ) async {
      final harness = ShellHarness(
        transitResponses: const ['plain text one', 'plain text two'],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await tapIdleAction(tester, 'starter_route');
      await pumpUntilShell(
        tester,
        () => harness.transitModel.promptLog.length >= 2,
      );
      await pumpUntilShell(
        tester,
        () => find
            .byKey(const ValueKey('genui-plain-answer-card'))
            .evaluate()
            .isNotEmpty,
      );

      expect(
        find.byKey(const ValueKey('genui-plain-answer-card')),
        findsOneWidget,
      );
      expect(find.byType(GenUiErrorCard), findsNothing);
      expect(find.textContaining('plain text two'), findsOneWidget);
    });

    testWidgets(
      'global idle actions replace Bay Area starters outside the Bay Area',
      (tester) async {
        final harness = ShellHarness(
          location: locationSnapshotInLondon(),
          city: londonTestCity,
        );
        addTearDown(harness.dispose);
        await harness.pump(tester);

        expect(idleAction('global_departures'), findsOneWidget);
        expect(idleAction('global_reach'), findsOneWidget);
        expect(idleAction('global_status'), findsOneWidget);
        expect(idleAction('nearby_departures'), findsNothing);
        expect(idleAction('starter_route'), findsNothing);
        expect(idleAction('starter_departures'), findsNothing);
        expect(find.textContaining('Live departures · London'), findsWidgets);

        await tapIdleAction(tester, 'global_departures');
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        expect(
          harness.transitModel.promptLog.first,
          contains(
            'Request: Next departures from the closest transit stop to my '
            'current location',
          ),
        );
      },
    );

    testWidgets(
      'global idle chips skip a stale far-away Explore city label',
      (tester) async {
        // Default harness city is San Francisco while the fix is in London;
        // the chips must not claim San Francisco.
        final harness = ShellHarness(location: locationSnapshotInLondon());
        addTearDown(harness.dispose);
        await harness.pump(tester);

        expect(idleAction('global_departures'), findsOneWidget);
        expect(
          find.textContaining('Live departures · San Francisco'),
          findsNothing,
        );
      },
    );

    testWidgets(
      'nearby row outside the Bay Area sends the global departures query',
      (tester) async {
        final harness = ShellHarness(location: locationSnapshotInLondon());
        addTearDown(harness.dispose);
        await harness.pump(tester);

        await tester.tap(
          find.textContaining('Departures near your location').first,
        );
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        expect(
          harness.transitModel.promptLog.first,
          contains(
            'Request: Next departures from the closest transit stop to my '
            'current location',
          ),
        );
      },
    );

    testWidgets(
      'nearby-stop idle view renders the stop and sends departures',
      (tester) async {
        final harness = ShellHarness(
          location: locationSnapshotNear4thAndKing(),
        );
        addTearDown(harness.dispose);
        await harness.pump(tester);

        expect(find.textContaining('4th & King'), findsWidgets);
        expect(idleAction('nearby_departures'), findsOneWidget);
        expect(idleAction('route_saved_itinerary'), findsNothing);
        expect(harness.transitModel.promptLog, isEmpty);

        await tapIdleAction(tester, 'nearby_departures');
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        expect(
          harness.transitModel.promptLog.first,
          contains('Request: Next departures from 4th & King'),
        );
      },
    );

    testWidgets(
      'saved-itinerary idle route action sends planner-backed request',
      (tester) async {
        final harness = ShellHarness(stops: savedItineraryStops);
        addTearDown(harness.dispose);
        await harness.pump(tester);

        final routeRequest = transitRouteRequestFor(savedItineraryStops)!;

        expect(idleAction('route_saved_itinerary'), findsOneWidget);
        expect(harness.transitModel.promptLog, isEmpty);

        await tapIdleAction(tester, 'route_saved_itinerary');
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        final prompt = harness.transitModel.promptLog.first;
        expect(prompt, contains('Request: $routeRequest'));
        expect(
          prompt,
          contains('Saved itinerary transit planner status: available'),
        );
        expect(prompt, contains('Ordered saved-itinerary planner facts JSON'));
        expect(prompt, contains('"status": "available"'));
        expect(prompt, contains('"component": "TransitItinerary"'));
        expect(prompt, contains('"depart": "9:30"'));
        expect(prompt, contains('"arrive": "9:42"'));
        expect(prompt, contains('"duration": 12'));
        // Hop coordinates ride along so the map can draw the route anywhere.
        expect(prompt, contains('"fromLat"'));
        expect(prompt, contains('"toLng"'));
        expect(prompt, contains('Render exactly one TransitItinerary'));
      },
    );

    testWidgets('idle first view does not call the model before a tap', (
      tester,
    ) async {
      final harness = ShellHarness(
        location: locationSnapshotNear4thAndKing(),
        stops: savedItineraryStops,
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      expect(idleAction('nearby_departures'), findsOneWidget);
      expect(idleAction('route_saved_itinerary'), findsOneWidget);
      expect(harness.transitModel.promptLog, isEmpty);
      expect(harness.exploreModel.promptLog, isEmpty);
    });

    testWidgets(
      'idle view updates when location or itinerary changes',
      (tester) async {
        final harness = ShellHarness();
        addTearDown(harness.dispose);
        await harness.pump(tester);

        expect(idleAction('nearby_departures'), findsNothing);
        expect(idleAction('route_saved_itinerary'), findsNothing);

        harness.locationController.value = locationSnapshotNear4thAndKing();
        await tester.pump();

        expect(find.textContaining('4th & King'), findsWidgets);
        expect(idleAction('nearby_departures'), findsOneWidget);
        expect(idleAction('route_saved_itinerary'), findsNothing);

        harness.itineraryOf(tester).replaceAll(savedItineraryStops);
        await tester.pump();

        expect(idleAction('nearby_departures'), findsOneWidget);
        expect(idleAction('route_saved_itinerary'), findsOneWidget);
        expect(harness.transitModel.promptLog, isEmpty);
      },
    );

    testWidgets('nearby stop row sends a departures query', (tester) async {
      final harness = ShellHarness(
        location: locationSnapshotNear4thAndKing(),
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await tester.tap(find.textContaining('4th & King').first);
      await pumpUntilShell(
        tester,
        () => harness.transitModel.promptLog.isNotEmpty,
      );

      expect(
        harness.transitModel.promptLog.first,
        contains('Request: Next departures from 4th & King'),
      );
    });

    testWidgets('focused search suggestions use generated action keys', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final harness = ShellHarness();
        addTearDown(harness.dispose);
        await harness.pump(tester);

        await tester.tap(find.byKey(const ValueKey('shell-search-field')));
        await tester.pump();

        expect(searchSuggestion('starter_route'), findsOneWidget);
        expect(searchSuggestion('starter_departures'), findsOneWidget);
        expect(searchSuggestion('starter_status'), findsOneWidget);

        await tester.tap(searchSuggestion('starter_departures'));
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        expect(
          harness.transitModel.promptLog.first,
          contains('Request: Next trains from Embarcadero'),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('bottom sheet raises and lowers with mouse drags', (
      tester,
    ) async {
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);

      final sheet = find.byKey(const ValueKey('transit-sheet-scrollable'));
      final handle = find.byKey(const ValueKey('transit-sheet-drag-handle'));
      expect(sheet, findsOneWidget);
      expect(handle, findsOneWidget);

      final initialTop = tester.getTopLeft(sheet).dy;
      final lowerGesture = await tester.startGesture(
        tester.getCenter(handle),
        kind: PointerDeviceKind.mouse,
      );
      await lowerGesture.moveBy(const Offset(0, 280));
      await tester.pump();
      await lowerGesture.up();
      await tester.pumpAndSettle();

      final loweredTop = tester.getTopLeft(sheet).dy;
      expect(loweredTop, greaterThan(initialTop + 80));

      final raiseGesture = await tester.startGesture(
        tester.getCenter(handle),
        kind: PointerDeviceKind.mouse,
      );
      await raiseGesture.moveBy(const Offset(0, -280));
      await tester.pump();
      await raiseGesture.up();
      await tester.pumpAndSettle();

      final raisedTop = tester.getTopLeft(sheet).dy;
      expect(raisedTop, lessThan(loweredTop - 80));
    });

    testWidgets(
      'itinerary badge opens the sheet and Route this trip plans the day',
      (tester) async {
        final harness = ShellHarness(stops: savedItineraryStops);
        addTearDown(harness.dispose);
        await harness.pump(tester);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('itinerary-badge')), findsOneWidget);
        expect(find.text('2'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('itinerary-badge')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('itinerary-sheet')), findsOneWidget);
        expect(find.text('Coffee'), findsOneWidget);
        expect(find.text('Museum'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('itinerary-route-trip')));
        await pumpUntilShell(
          tester,
          () => harness.transitModel.promptLog.isNotEmpty,
        );

        final prompt = harness.transitModel.promptLog.first;
        expect(prompt, contains('Saved itinerary stops in order'));
        expect(
          prompt,
          contains('Request: Route this saved itinerary in order'),
        );
        expect(prompt, contains('Coffee'));
        expect(prompt, contains('Museum'));
        expect(
          prompt,
          contains('Saved itinerary transit planner status: available'),
        );
        expect(prompt, contains('"component": "TransitItinerary"'));
        expect(prompt, contains(r'"fare": "$2.75"'));
      },
    );

    testWidgets('there is no bottom navigation bar', (tester) async {
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);

      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byType(BottomNavigationBar), findsNothing);
    });
  });
}
