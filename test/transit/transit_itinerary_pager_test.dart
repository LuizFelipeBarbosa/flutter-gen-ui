import 'package:bayhop/transit/transit_itinerary_pager.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _alternativesSegments() {
  return {
    'segments': [
      {
        'index': 1,
        'status': 'alternatives',
        'from': 'Ferry Building',
        'to': 'Tartine Bakery',
        'fromLat': 37.79541,
        'fromLng': -122.39375,
        'toLat': 37.76132,
        'toLng': -122.42405,
        'requestedDeparture': '2026-07-05 11:30',
        'note': 'No transit route was found for this hop.',
        'walk': {
          'mins': 52,
          'distanceMeters': 4100,
          'depart': '11:30',
          'arrive': '12:22',
        },
        'drive': {
          'mins': 14,
          'distanceMeters': 5600,
          'depart': '11:30',
          'arrive': '11:44',
        },
      },
    ],
  };
}

Map<String, Object?> _journeyJson({
  required String from,
  required String to,
  required String depart,
  required String arrive,
  required String line,
  bool recommended = false,
  String fare = '',
}) {
  return {
    'recommended': recommended,
    'from': from,
    'to': to,
    'depart': depart,
    'arrive': arrive,
    'duration': 10,
    'changes': 0,
    if (fare.isNotEmpty) 'fare': fare,
    'crowd': 'Some seats',
    'legs': [
      {'type': 'ride', 'line': line, 'from': from, 'to': to, 'mins': 10},
    ],
  };
}

Map<String, Object?> _threeSegments({int recommendedIndex = 0}) {
  return {
    'segments': [
      {
        'index': 1,
        'status': 'available',
        'from': 'Current location',
        'to': 'Coffee',
        'journey': _journeyJson(
          from: 'Current location',
          to: 'Coffee',
          depart: '10:00',
          arrive: '10:10',
          line: 'bart-red',
          recommended: recommendedIndex == 0,
          fare: r'$2.75',
        ),
      },
      {
        'index': 2,
        'status': 'unavailable',
        'from': 'Coffee',
        'to': 'Museum',
        'note': 'No route. Do not fabricate times for this segment.',
      },
      {
        'index': 3,
        'status': 'available',
        'from': 'Museum',
        'to': 'Dinner',
        'journey': _journeyJson(
          from: 'Museum',
          to: 'Dinner',
          depart: '11:30',
          arrive: '11:40',
          line: 'muni-n',
          recommended: recommendedIndex == 2,
        ),
      },
    ],
  };
}

void main() {
  testWidgets('TransitItineraryPager renders the first leg and auto-selects', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(_threeSegments()),
      ),
    );
    await tester.pump();

    expect(find.text('Saved itinerary'), findsOneWidget);
    expect(find.text('Leg 1 of 3'), findsOneWidget);
    expect(find.text('Current location → Coffee'), findsOneWidget);
    expect(find.text('10:00 → 10:10'), findsOneWidget);
    expect(find.text(r'$2.75'), findsOneWidget);
    expect(find.text('BART Red · 10m'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      expect(find.byKey(ValueKey('itinerary-dot-$i')), findsOneWidget);
    }

    expect(selections, hasLength(1));
    expect(selections.single.journey.to, 'Coffee');
  });

  testWidgets('swiping pages through legs and selects routable journeys', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(_threeSegments()),
      ),
    );
    await tester.pump();
    expect(selections, hasLength(1));

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();

    // The note page shows the un-routable hop without selecting anything.
    expect(find.text('Leg 2 of 3'), findsOneWidget);
    expect(find.text('Coffee → Museum'), findsOneWidget);
    expect(
      find.textContaining('No route. Do not fabricate times'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
    expect(selections, hasLength(1));

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(find.text('Leg 3 of 3'), findsOneWidget);
    expect(find.text('Museum → Dinner'), findsOneWidget);
    expect(selections, hasLength(2));
    expect(selections.last.journey.to, 'Dinner');
  });

  testWidgets('opens on the recommended leg when it is not first', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(
          _threeSegments(recommendedIndex: 2),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Leg 3 of 3'), findsOneWidget);
    expect(find.text('Museum → Dinner'), findsOneWidget);
    expect(selections, hasLength(1));
    expect(selections.single.journey.to, 'Dinner');
  });

  testWidgets('a single-leg itinerary hides the leg counter and dots', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson({
          'segments': [
            {
              'status': 'available',
              'from': 'Home',
              'to': 'Ferry Building',
              'journey': _journeyJson(
                from: 'Home',
                to: 'Ferry Building',
                depart: '9:00',
                arrive: '9:10',
                line: 'bart-yellow',
                recommended: true,
              ),
            },
          ],
        }),
      ),
    );
    await tester.pump();

    expect(find.text('Home → Ferry Building'), findsOneWidget);
    expect(find.textContaining('Leg 1 of'), findsNothing);
    expect(find.byKey(const ValueKey('itinerary-dot-0')), findsNothing);
  });

  testWidgets('step-by-step expands for the visible leg and follows swipes', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(_threeSegments()),
      ),
    );
    await tester.pump();

    expect(find.text('Ride to Coffee'), findsNothing);
    await tester.tap(find.byType(TransitStepsToggleHint));
    await tester.pumpAndSettle();
    expect(find.text('Ride to Coffee'), findsOneWidget);

    // The note page has no steps; the open state carries to the next
    // routable leg.
    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.byType(TransitStepsToggleHint), findsNothing);

    await tester.drag(find.byType(PageView), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Ride to Dinner'), findsOneWidget);
  });

  testWidgets('renders a warning note when no segments are supplied', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(const {'segments': []}),
      ),
    );

    expect(find.byType(TransitNoteCard), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('an alternatives hop shows walk/drive chips and selects walk', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(_alternativesSegments()),
      ),
    );
    await tester.pump();

    expect(find.text('Ferry Building → Tartine Bakery'), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-chip-walk-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('mode-chip-drive-0')), findsOneWidget);
    expect(find.text('Walk · 52 min'), findsOneWidget);
    expect(find.text('Drive · 14 min'), findsOneWidget);
    // Walk is the default: its hero and clocks show.
    expect(find.text('52'), findsOneWidget);
    expect(find.text('11:30 → 12:22'), findsOneWidget);
    expect(find.text('4.1 km'), findsOneWidget);

    expect(selections, hasLength(1));
    final selection = selections.single;
    expect(selection.mode, TransitRouteMode.walk);
    expect(selection.journey.duration, 52);
    expect(selection.journey.depart, '11:30');
    expect(selection.journey.arrive, '12:22');
    expect(selection.origin?.latitude, closeTo(37.79541, 1e-9));
    expect(selection.origin?.longitude, closeTo(-122.39375, 1e-9));
    expect(selection.destination?.latitude, closeTo(37.76132, 1e-9));
    expect(selection.destination?.longitude, closeTo(-122.42405, 1e-9));
  });

  testWidgets('tapping the drive chip re-publishes a drive selection', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson(_alternativesSegments()),
      ),
    );
    await tester.pump();
    expect(selections, hasLength(1));

    await tester.tap(find.byKey(const ValueKey('mode-chip-drive-0')));
    await tester.pumpAndSettle();

    expect(find.text('14'), findsOneWidget);
    expect(find.text('11:30 → 11:44'), findsOneWidget);
    expect(selections, hasLength(2));
    expect(selections.last.mode, TransitRouteMode.drive);
    expect(selections.last.journey.duration, 14);

    // Re-tapping the already-selected chip does not re-publish.
    await tester.tap(find.byKey(const ValueKey('mode-chip-drive-0')));
    await tester.pumpAndSettle();
    expect(selections, hasLength(2));
  });

  testWidgets('a transit segment selection carries hop coordinates', (
    tester,
  ) async {
    final selections = <TransitRouteSelection>[];

    await tester.pumpWidget(
      _TestApp(
        selections: selections,
        child: TransitItineraryPager.fromJson({
          'segments': [
            {
              'status': 'available',
              'from': 'Praca da Se',
              'to': 'Beco do Batman',
              'fromLat': -23.5503,
              'fromLng': -46.6339,
              'toLat': -23.5588,
              'toLng': -46.6889,
              'journey': _journeyJson(
                from: 'Praca da Se',
                to: 'Beco do Batman',
                depart: '10:00',
                arrive: '10:10',
                line: 'regional-transit',
                recommended: true,
              ),
            },
          ],
        }),
      ),
    );
    await tester.pump();

    expect(selections, hasLength(1));
    final selection = selections.single;
    expect(selection.mode, TransitRouteMode.transit);
    expect(selection.origin?.latitude, closeTo(-23.5503, 1e-9));
    expect(selection.destination?.longitude, closeTo(-46.6889, 1e-9));
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.selections, required this.child});

  final List<TransitRouteSelection> selections;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: TransitRouteSelectionScope(
          onRouteSelected: selections.add,
          child: SingleChildScrollView(child: child),
        ),
      ),
    );
  }
}
