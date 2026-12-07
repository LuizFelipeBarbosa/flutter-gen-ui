import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  String journeySurface(String id) => a2uiResponse(id, const [
    {
      'id': 'root',
      'component': 'TransitJourney',
      'recommended': true,
      'tag': 'Direct',
      'from': 'Downtown Berkeley',
      'to': 'Powell St',
      'depart': '9:10',
      'arrive': '9:38',
      'duration': 28,
      'changes': 0,
      'fare': '5.20',
      'crowd': 'Some seats',
      'legs': [
        {
          'type': 'ride',
          'line': 'bart-red',
          'from': 'Downtown Berkeley',
          'to': 'Powell St',
          'mins': 28,
          'stops': 8,
        },
      ],
    },
  ]);

  group('shell transit mode', () {
    testWidgets('journey watch banner dismisses or replans with live facts', (
      tester,
    ) async {
      final departures = _WatchDepartures([15, 14, 15, 14]);
      final h = ShellHarness(
        transitResponses: [journeySurface('watched')],
        liveDeparturesClient: departures,
      );
      addTearDown(h.dispose);
      await h.pump(tester);

      await tapIdleAction(tester, 'starter_route');
      await pumpUntil(
        tester,
        () => find.byType(TransitJourneyCard).evaluate().isNotEmpty,
      );
      final watch = tester
          .widget<JourneyWatchScope>(find.byType(JourneyWatchScope))
          .controller;
      final beforeCount = h.transitModel.promptLog.length;

      await tester.ensureVisible(find.text('Watch'));
      await tester.tap(find.text('Watch'));
      await pumpUntil(tester, () => departures.fetches == 1);
      await watch.pollNow();
      await tester.pump();
      expect(find.textContaining('now leaves in ~14 min'), findsOneWidget);

      await tester.ensureVisible(find.text('Dismiss'));
      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      expect(watch.state.status, JourneyWatchStatus.idle);
      expect(h.transitModel.promptLog, hasLength(beforeCount));

      await tester.ensureVisible(find.text('Watch'));
      await tester.tap(find.text('Watch'));
      await pumpUntil(tester, () => departures.fetches == 3);
      await watch.pollNow();
      await tester.pump();
      await tester.ensureVisible(find.text('Replan'));
      await tester.tap(find.text('Replan'));
      await pumpUntil(
        tester,
        () => h.transitModel.promptLog.any((p) => p.contains('LIVE UPDATE')),
      );
      expect(watch.state.status, JourneyWatchStatus.idle);
      expect(
        h.transitModel.promptLog.last,
        contains('LIVE UPDATE from the live departures feed'),
      );
    });

    testWidgets(
      'starter actions, degraded banner, and prose plain answer work',
      (
        tester,
      ) async {
        final bad = invalidSurfaceResponse('degraded');
        final h = ShellHarness(
          transitResponses: [bad, bad, 'plain one', 'plain two'],
        );
        addTearDown(h.dispose);
        await h.pump(tester);
        expect(find.byType(NavigationBar), findsNothing);
        expect(find.byType(BottomNavigationBar), findsNothing);

        await tapIdleAction(tester, 'starter_route');
        await pumpUntil(
          tester,
          () => find
              .byKey(const ValueKey('genui-degraded-banner'))
              .evaluate()
              .isNotEmpty,
        );
        expect(
          h.transitModel.promptLog.first,
          contains('Request: Downtown Berkeley to SFO, leave now'),
        );

        final regen = find.byKey(const ValueKey('genui-degraded-regenerate'));
        await tester.ensureVisible(regen);
        await tester.pump();
        await tester.tap(regen);
        await pumpUntil(
          tester,
          () => find
              .byKey(const ValueKey('genui-plain-answer-card'))
              .evaluate()
              .isNotEmpty,
        );
        expect(find.byType(GenUiErrorCard), findsNothing);
        expect(find.textContaining('plain two'), findsOneWidget);
      },
    );

    testWidgets(
      'global idle actions replace Bay Area starters outside Bay Area',
      (
        tester,
      ) async {
        final h = ShellHarness(
          location: locationSnapshotInLondon(),
          city: londonTestCity,
        );
        addTearDown(h.dispose);
        await h.pump(tester);

        expect(idleAction('global_departures'), findsOneWidget);
        expect(idleAction('global_reach'), findsOneWidget);
        expect(idleAction('global_status'), findsOneWidget);
        expect(idleAction('starter_route'), findsNothing);
        expect(find.textContaining('Live departures · London'), findsWidgets);

        await tester.tap(
          find.textContaining('Departures near your location').first,
        );
        await pumpUntil(tester, () => h.transitModel.promptLog.isNotEmpty);
        expect(
          h.transitModel.promptLog.first,
          contains('Request: Next departures from the closest transit stop'),
        );

        // Stale far-away Explore city (SF) is skipped when fix is London.
        final h2 = ShellHarness(location: locationSnapshotInLondon());
        addTearDown(h2.dispose);
        await h2.pump(tester);
        expect(
          find.textContaining('Live departures · San Francisco'),
          findsNothing,
        );
      },
    );

    testWidgets('idle view updates reactively with location and itinerary', (
      tester,
    ) async {
      final h = ShellHarness();
      addTearDown(h.dispose);
      await h.pump(tester);
      expect(idleAction('nearby_departures'), findsNothing);
      expect(idleAction('route_saved_itinerary'), findsNothing);

      h.locationController.value = locationSnapshotNear4thAndKing();
      await tester.pump();
      expect(find.textContaining('4th & King'), findsWidgets);
      expect(idleAction('nearby_departures'), findsOneWidget);

      h.itineraryOf(tester).replaceAll(savedItineraryStops);
      await tester.pump();
      expect(idleAction('route_saved_itinerary'), findsOneWidget);
      expect(h.transitModel.promptLog, isEmpty);

      await tester.tap(find.textContaining('4th & King').first);
      await pumpUntil(tester, () => h.transitModel.promptLog.isNotEmpty);
      expect(
        h.transitModel.promptLog.first,
        contains('Request: Next departures from 4th & King'),
      );
    });

    testWidgets(
      'saved itinerary route action and badge sheet send planner facts',
      (
        tester,
      ) async {
        final h = ShellHarness(stops: savedItineraryStops);
        addTearDown(h.dispose);
        await h.pump(tester);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('itinerary-badge')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('itinerary-sheet')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('itinerary-route-trip')));
        await pumpUntil(tester, () => h.transitModel.promptLog.isNotEmpty);

        final p = h.transitModel.promptLog.first;
        expect(
          p,
          contains('Request: ${transitRouteRequestFor(savedItineraryStops)}'),
        );
        expect(
          p,
          contains('Saved itinerary transit planner status: available'),
        );
        expect(p, contains('"component": "TransitItinerary"'));
        expect(p, contains('"depart": "9:30"'));
        expect(p, contains('"fromLat"'));
        expect(p, contains(r'"fare": "$2.75"'));
      },
    );

    testWidgets('focused search suggestions and mouse sheet drag work', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final h = ShellHarness();
        addTearDown(h.dispose);
        await h.pump(tester);

        final sheet = find.byKey(const ValueKey('transit-sheet-scrollable'));
        final handle = find.byKey(const ValueKey('transit-sheet-drag-handle'));
        final initialTop = tester.getTopLeft(sheet).dy;
        final down = await tester.startGesture(
          tester.getCenter(handle),
          kind: PointerDeviceKind.mouse,
        );
        await down.moveBy(const Offset(0, 280));
        await tester.pump();
        await down.up();
        await tester.pumpAndSettle();
        final loweredTop = tester.getTopLeft(sheet).dy;
        expect(loweredTop, greaterThan(initialTop + 80));

        final up = await tester.startGesture(
          tester.getCenter(handle),
          kind: PointerDeviceKind.mouse,
        );
        await up.moveBy(const Offset(0, -280));
        await tester.pump();
        await up.up();
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(sheet).dy, lessThan(loweredTop - 80));

        await tester.tap(find.byKey(const ValueKey('shell-search-field')));
        await tester.pump();
        expect(searchSuggestion('starter_route'), findsOneWidget);
        expect(searchSuggestion('starter_departures'), findsOneWidget);
        await tester.tap(searchSuggestion('starter_departures'));
        await pumpUntil(tester, () => h.transitModel.promptLog.isNotEmpty);
        expect(
          h.transitModel.promptLog.first,
          contains('Request: Next trains from Embarcadero'),
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}

class _WatchDepartures extends LiveDeparturesClient {
  _WatchDepartures(this.minutes);
  final List<int> minutes;
  int fetches = 0;

  @override
  Future<LiveDepartureBoard> fetchBartDepartures(String stationAbbr) async =>
      LiveDepartureBoard(
        station: 'Downtown Berkeley',
        departures: [
          LiveDeparture(
            line: 'bart-red',
            destination: 'Millbrae',
            minutes: minutes[fetches++],
          ),
        ],
      );
}
