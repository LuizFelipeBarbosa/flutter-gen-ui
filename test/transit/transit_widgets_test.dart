import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  testWidgets('TransitJourneyCard renders route details', (tester) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Direct',
          'from': 'Downtown Berkeley',
          'to': 'SFO',
          'depart': '9:05',
          'arrive': '10:03',
          'duration': 58,
          'changes': 0,
          'fare': '11.95',
          'crowd': 'Some seats',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-red',
              'from': 'Downtown Berkeley',
              'to': 'SFO',
              'mins': 58,
              'stops': 18,
            },
          ],
        }),
      ),
    );

    expect(find.text('Recommended'), findsOneWidget);
    expect(find.text('9:05 → 10:03'), findsOneWidget);
    expect(find.text('BART Red · 58m'), findsOneWidget);
    expect(find.text('Ride to SFO'), findsOneWidget);
    expect(find.textContaining('Depart Downtown Berkeley'), findsOneWidget);
    expect(find.textContaining('Arrive SFO'), findsOneWidget);
  });

  test('fareLabel dollar-prefixes bare amounts only', () {
    TransitJourney journey(String fare) =>
        TransitJourney.fromJson({'from': 'A', 'to': 'B', 'fare': fare});

    expect(journey('11.95').fareLabel, r'$11.95');
    expect(journey(r'$4.20').fareLabel, r'$4.20');
    expect(journey('£2.80').fareLabel, '£2.80');
    expect(journey('¥210').fareLabel, '¥210');
    expect(journey('2.40 PLN').fareLabel, '2.40 PLN');
    expect(journey('3.75-10.50').fareLabel, r'$3.75-10.50');
    expect(journey('').fareLabel, '');
  });

  testWidgets('TransitLegChips labels and colors each leg', (tester) async {
    await tester.pumpWidget(
      const _TestApp(
        child: TransitLegChips(
          legs: [
            TransitLeg(type: TransitLegType.walk, minutes: 4, to: 'Station'),
            TransitLeg(type: TransitLegType.ride, minutes: 17, line: 'muni-n'),
            TransitLeg(
              type: TransitLegType.change,
              minutes: 5,
              station: 'Embarcadero',
            ),
            TransitLeg(
              type: TransitLegType.ride,
              minutes: 30,
              line: 'caltrain',
            ),
          ],
        ),
      ),
    );

    expect(find.text('4 min'), findsOneWidget);
    expect(find.byIcon(Icons.directions_walk_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward_rounded), findsOneWidget);
    // The operator is not repeated when the line name already carries it.
    expect(find.text('Caltrain · 30m'), findsOneWidget);

    final muniLine = lineFor('muni-n');
    final chipText = tester.widget<Text>(find.text('Muni N Judah · 17m'));
    expect(chipText.style?.color, muniLine.textColor);
    final chipBox = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Muni N Judah · 17m'),
            matching: find.byType(Container),
          )
          .first,
    );
    expect((chipBox.decoration as BoxDecoration?)?.color, muniLine.color);
  });

  testWidgets('TransitJourneyCard auto-selects recommended route', (
    tester,
  ) async {
    TransitJourney? selectedJourney;

    await tester.pumpWidget(
      _TestApp(
        child: TransitRouteSelectionScope(
          onRouteSelected: (selection) => selectedJourney = selection.journey,
          child: TransitJourneyCard.fromJson(const {
            'recommended': true,
            'tag': 'Direct',
            'from': 'Downtown Berkeley',
            'to': 'SFO',
            'depart': '9:05',
            'arrive': '10:03',
            'duration': 58,
            'changes': 0,
            'fare': '11.95',
            'crowd': 'Some seats',
            'legs': [
              {
                'type': 'ride',
                'line': 'bart-red',
                'from': 'Downtown Berkeley',
                'to': 'SFO',
                'mins': 58,
                'stops': 18,
              },
            ],
          }),
        ),
      ),
    );
    await tester.pump();

    expect(selectedJourney, isNotNull);
    expect(selectedJourney!.to, 'SFO');
  });

  testWidgets('TransitJourneyCard rejects zero-minute placeholder routes', (
    tester,
  ) async {
    TransitJourney? selectedJourney;

    await tester.pumpWidget(
      _TestApp(
        child: TransitRouteSelectionScope(
          onRouteSelected: (selection) => selectedJourney = selection.journey,
          child: TransitJourneyCard.fromJson(const {
            'recommended': true,
            'tag': 'Planner-backed',
            'from': 'Coffee',
            'to': 'Museum',
            'depart': '9:00',
            'arrive': '9:00',
            'duration': 0,
            'changes': 0,
            'legs': [
              {
                'type': 'ride',
                'line': 'regional-transit',
                'from': 'Coffee',
                'to': 'Museum',
                'mins': 0,
              },
            ],
          }),
        ),
      ),
    );
    await tester.pump();

    expect(selectedJourney, isNull);
    expect(find.byType(TransitNoteCard), findsOneWidget);
    expect(
      find.textContaining('Transit timing is unavailable'),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
  });

  testWidgets('TransitJourneyCard selects route when tapped', (tester) async {
    TransitJourney? selectedJourney;

    await tester.pumpWidget(
      _TestApp(
        child: TransitRouteSelectionScope(
          onRouteSelected: (selection) => selectedJourney = selection.journey,
          child: TransitJourneyCard.fromJson(const {
            'recommended': false,
            'tag': 'Direct',
            'from': 'Downtown Berkeley',
            'to': 'SFO',
            'depart': '9:05',
            'arrive': '10:03',
            'duration': 58,
            'changes': 0,
            'fare': '11.95',
            'crowd': 'Some seats',
            'legs': [
              {
                'type': 'ride',
                'line': 'bart-red',
                'from': 'Downtown Berkeley',
                'to': 'SFO',
                'mins': 58,
                'stops': 18,
              },
            ],
          }),
        ),
      ),
    );

    expect(selectedJourney, isNull);

    await tester.tap(find.byType(TransitJourneyCard));
    await tester.pump();

    expect(selectedJourney, isNotNull);
    expect(selectedJourney!.from, 'Downtown Berkeley');
  });

  testWidgets('TransitJourneyCard normalizes OAK connector leg only', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Airport',
          'from': 'Downtown Berkeley',
          'to': 'Oakland Airport',
          'depart': '11:12',
          'arrive': '12:10',
          'duration': 58,
          'changes': 1,
          'fare': '12.20',
          'crowd': 'Some seats',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-orange',
              'from': 'Downtown Berkeley',
              'to': 'Coliseum',
              'mins': 25,
              'stops': 9,
            },
            {
              'type': 'change',
              'station': 'Coliseum',
              'mins': 4,
            },
            {
              'type': 'ride',
              'line': 'bart-beige',
              'from': 'Coliseum',
              'to': 'Oakland Airport',
              'mins': 30,
              'stops': 2,
            },
          ],
        }),
      ),
    );

    expect(find.text('58'), findsOneWidget);
    expect(find.text('11:12 → 12:10'), findsOneWidget);
    expect(find.textContaining('Arrive Oakland Airport'), findsOneWidget);
    expect(find.textContaining('1 stops · 9 min'), findsOneWidget);
  });

  testWidgets('TransitJourneyCard preserves planner timing over leg totals', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Direct',
          'from': 'Downtown Berkeley',
          'to': 'SFO',
          'depart': '9:05',
          'arrive': '9:25',
          'duration': 20,
          'changes': 0,
          'fare': '11.95',
          'crowd': 'Some seats',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-red',
              'from': 'Downtown Berkeley',
              'to': 'SFO',
              'mins': 58,
              'stops': 18,
            },
          ],
        }),
      ),
    );

    expect(find.text('20'), findsOneWidget);
    expect(find.text('9:05 → 9:25'), findsOneWidget);
  });

  testWidgets('TransitJourneyCard falls back to leg timing when absent', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Direct',
          'from': 'Downtown Berkeley',
          'to': 'SFO',
          'depart': '9:05',
          'changes': 0,
          'fare': '11.95',
          'crowd': 'Some seats',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-red',
              'from': 'Downtown Berkeley',
              'to': 'SFO',
              'mins': 58,
              'stops': 18,
            },
          ],
        }),
      ),
    );

    expect(find.text('58'), findsOneWidget);
    expect(find.text('9:05 → 10:03'), findsOneWidget);
  });

  testWidgets('TransitJourneyCard treats placeholder arrival as missing', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Direct',
          'from': 'Downtown Berkeley',
          'to': 'SFO',
          'depart': '9:05',
          'arrive': '--:--',
          'changes': 0,
          'fare': '11.95',
          'crowd': 'Some seats',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-red',
              'from': 'Downtown Berkeley',
              'to': 'SFO',
              'mins': 58,
              'stops': 18,
            },
          ],
        }),
      ),
    );

    expect(find.text('58'), findsOneWidget);
    expect(find.text('9:05 → 10:03'), findsOneWidget);
    expect(find.textContaining('--:--'), findsNothing);
  });

  testWidgets('TransitJourneyCard wraps computed arrival after midnight', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Late',
          'from': 'Origin',
          'to': 'Destination',
          'depart': '23:50',
          'changes': 0,
          'fare': '2.75',
          'crowd': 'Quiet',
          'legs': [
            {
              'type': 'ride',
              'line': 'regional-transit',
              'from': 'Origin',
              'to': 'Destination',
              'mins': 20,
            },
          ],
        }),
      ),
    );

    expect(find.text('23:50 → 0:10'), findsOneWidget);
  });

  testWidgets('TransitJourneyCard leaves non-connector beige legs alone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitJourneyCard.fromJson(const {
          'recommended': true,
          'tag': 'Estimate',
          'from': 'MacArthur',
          'to': 'SFO',
          'depart': '10:00',
          'arrive': '10:30',
          'duration': 30,
          'changes': 0,
          'fare': '8.40',
          'crowd': 'Quiet',
          'legs': [
            {
              'type': 'ride',
              'line': 'bart-beige',
              'from': 'MacArthur',
              'to': 'SFO',
              'mins': 30,
              'stops': 7,
            },
          ],
        }),
      ),
    );

    expect(find.text('10:00 → 10:30'), findsOneWidget);
    expect(find.textContaining('7 stops · 30 min'), findsOneWidget);
  });

  testWidgets('TransitDeparturesCard renders departure rows', (tester) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitDeparturesCard.fromJson(const {
          'station': 'Embarcadero',
          'live': true,
          'list': [
            {
              'line': 'bart-yellow',
              'dest': 'SFO / Millbrae',
              'plat': '2',
              'mins': 2,
            },
            {
              'line': 'muni-n',
              'dest': 'Ocean Beach',
              'mins': 3,
            },
          ],
        }),
      ),
    );

    expect(find.text('Embarcadero'), findsOneWidget);
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('SFO / Millbrae'), findsOneWidget);
    expect(find.text('Ocean Beach'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('TransitDeparturesCard renders live 511 metadata', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitDeparturesCard.fromJson(const {
          'station': 'Ferry Building',
          'live': true,
          'list': [
            {
              'line': 'regional-ferry',
              'lineLabel': 'Larkspur Ferry',
              'operatorName': 'Golden Gate Ferry',
              'mode': 'ferry',
              'dest': 'Larkspur',
              'mins': 5,
            },
          ],
        }),
      ),
    );

    expect(find.text('Ferry Building'), findsOneWidget);
    expect(find.text('Larkspur'), findsOneWidget);
    expect(
      find.text('Larkspur Ferry - Golden Gate Ferry - ferry'),
      findsOneWidget,
    );
  });

  testWidgets('TransitDeparturesCard renders service time before minutes', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitDeparturesCard.fromJson(const {
          'station': 'Embarcadero',
          'live': true,
          'statusLabel': 'Expected',
          'list': [
            {
              'line': 'muni-n',
              'dest': 'Ocean Beach',
              'mins': 4,
              'serviceTime': '2026-06-26T09:12:00-07:00',
              'serviceTimeKind': 'ExpectedDepartureTime',
              'timeStatusLabel': 'Expected',
            },
          ],
        }),
      ),
    );

    expect(find.text('Expected'), findsOneWidget);
    expect(find.text('9:12 AM'), findsOneWidget);
    expect(find.text('Expected - 4 min'), findsOneWidget);
    expect(find.text('Ocean Beach'), findsOneWidget);
  });

  testWidgets('TransitDeparturesCard renders clamped service times as now', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitDeparturesCard.fromJson(const {
          'station': 'Embarcadero',
          'live': true,
          'list': [
            {
              'line': 'muni-t',
              'dest': 'Sunnydale',
              'mins': 0,
              'serviceTime': '2026-06-26T09:00:00-07:00',
              'serviceTimeKind': 'AimedDepartureTime',
              'timeStatusLabel': 'Scheduled',
            },
          ],
        }),
      ),
    );

    expect(find.text('9:00 AM'), findsOneWidget);
    expect(find.text('Scheduled - Now'), findsOneWidget);
    expect(find.text('Sunnydale'), findsOneWidget);
  });

  testWidgets('TransitDeparturesCard keeps BART estimates relative', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: TransitDeparturesCard.fromJson(const {
          'station': 'Embarcadero',
          'live': true,
          'list': [
            {
              'line': 'bart-red',
              'dest': 'Richmond',
              'mins': 4,
              'serviceTime': '2026-06-26T09:12:00-07:00',
              'serviceTimeKind': 'RelativeDepartureMinutes',
              'timeStatusLabel': 'BART estimate',
            },
          ],
        }),
      ),
    );

    expect(find.text('9:12 AM'), findsNothing);
    expect(find.text('BART estimate - 4 min'), findsNothing);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('min'), findsOneWidget);
    expect(find.text('Richmond'), findsOneWidget);
  });

  testWidgets('LiveBartDeparturesBoard falls back to offline estimates', (
    tester,
  ) async {
    await tester.pumpWidget(
      _TestApp(
        child: LiveBartDeparturesBoard(
          stationAbbr: 'EMBR',
          stationName: 'Embarcadero',
          client: _FailingBartDeparturesClient(),
        ),
      ),
    );

    await tester.pump();

    expect(find.byType(TransitNoteCard), findsNothing);
    expect(find.text('BART offline estimates - retrying'), findsOneWidget);
    expect(find.text('Embarcadero'), findsOneWidget);
    expect(find.text('Estimated'), findsOneWidget);
    expect(find.text('SFO / Millbrae'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('LiveBartDeparturesBoard labels stale live data as cached', (
    tester,
  ) async {
    final client = _CachedThenFailingBartDeparturesClient();

    await tester.pumpWidget(
      _TestApp(
        child: LiveBartDeparturesBoard(
          stationAbbr: 'WCRK',
          stationName: 'Walnut Creek',
          client: client,
        ),
      ),
    );

    await tester.pump();
    expect(find.text('LIVE'), findsOneWidget);

    await tester.pump(const Duration(seconds: 30));
    await tester.pump();

    expect(find.text('Cached'), findsOneWidget);
    expect(find.textContaining('BART cached departures'), findsOneWidget);
    expect(find.text('Antioch'), findsOneWidget);
    expect(find.text('LIVE'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('TransitAlertCard renders status details', (tester) async {
    await tester.pumpWidget(
      const _TestApp(
        child: TransitAlertCard(
          line: 'bart-yellow',
          status: 'minor',
          detail: 'About 10-minute delays while trains recover.',
        ),
      ),
    );

    expect(find.text('Yellow Line'), findsOneWidget);
    expect(find.text('Minor delays'), findsOneWidget);
    expect(find.textContaining('10-minute delays'), findsOneWidget);
  });

  testWidgets('TransitExploreBranch dispatches open explore action', (
    tester,
  ) async {
    String? actionName;
    Map<String, Object?>? actionContext;

    await tester.pumpWidget(
      _TestApp(
        child: TransitExploreBranch(
          title: 'Explore near SFO',
          subtitle: 'Food and coffee after arrival',
          badge: 'Explore',
          destination: 'SFO',
          query: 'Explore places near SFO after taking BART',
          onAction: (name, context) {
            actionName = name;
            actionContext = context;
          },
        ),
      ),
    );

    await tester.tap(find.text('Explore near SFO'));
    await tester.pump();

    expect(actionName, 'open_explore');
    expect(
      actionContext?['query'],
      'Explore places near SFO after taking BART',
    );
    expect(actionContext?['destination'], 'SFO');
  });

  testWidgets('SuggestedFollowUps renders and dispatches a fresh query', (
    tester,
  ) async {
    String? actionName;
    Map<String, Object?>? actionContext;

    await tester.pumpWidget(
      _TestApp(
        child: SuggestedFollowUps(
          suggestions: const [
            SuggestedFollowUp(
              label: 'Leave after 6 pm',
              query:
                  'Show BART trips from Embarcadero to Berkeley leaving '
                  'after 6 pm today',
            ),
            SuggestedFollowUp(
              label: 'Compare with ferry',
              query:
                  'Compare transit trips from Embarcadero to Berkeley with '
                  'ferry options today',
            ),
          ],
          onAction: (name, context) {
            actionName = name;
            actionContext = context;
          },
        ),
      ),
    );

    expect(find.text('Leave after 6 pm'), findsOneWidget);
    expect(find.text('Compare with ferry'), findsOneWidget);

    await tester.tap(find.text('Leave after 6 pm'));
    await tester.pump();

    expect(actionName, 'follow_up');
    expect(
      actionContext?['query'],
      'Show BART trips from Embarcadero to Berkeley leaving after 6 pm today',
    );
    expect(actionContext?['label'], 'Leave after 6 pm');
  });

  testWidgets('TransitActionDelegate handles follow ups without fallthrough', (
    tester,
  ) async {
    final suggestions = <String>[];
    await tester.pumpWidget(
      const _TestApp(child: SizedBox.shrink()),
    );
    final buildContext = tester.element(find.byType(Scaffold));
    final delegate = TransitActionDelegate(
      onOpenExplore: null,
      onSuggestion: suggestions.add,
      itineraryController: null,
    );

    final handled = delegate.handleEvent(
      buildContext,
      UserActionEvent(
        name: 'follow_up',
        sourceComponentId: 'root',
        context: const {
          'query': 'Show BART trips from Embarcadero to Berkeley after 6 pm',
          'label': 'Leave after 6 pm',
        },
      ),
      _FakeSurfaceContext(),
      (_, _, _, _) => const SizedBox.shrink(),
    );

    expect(handled, isTrue);
    expect(suggestions, [
      'Show BART trips from Embarcadero to Berkeley after 6 pm',
    ]);
  });

  test('TransitLeg.fromJson parses lineColor, lineLabel, and operatorName', () {
    final leg = TransitLeg.fromJson(const {
      'type': 'ride',
      'line': 'regional-rail',
      'from': "King's Cross St. Pancras",
      'to': 'Oxford Circus',
      'mins': 12,
      'lineColor': '0019A8',
      'lineLabel': 'Victoria',
      'operatorName': 'TfL',
    });

    expect(leg.lineColor, '0019A8');
    expect(leg.lineLabel, 'Victoria');
    expect(leg.operatorName, 'TfL');
  });

  test(
    'TransitLeg.copyWith preserves lineColor, lineLabel, and operatorName',
    () {
      const leg = TransitLeg(
        type: TransitLegType.ride,
        minutes: 12,
        line: 'regional-rail',
        lineColor: '0019A8',
        lineLabel: 'Victoria',
        operatorName: 'TfL',
      );

      final copied = leg.copyWith(minutes: 20, stops: 4);

      expect(copied.lineColor, '0019A8');
      expect(copied.lineLabel, 'Victoria');
      expect(copied.operatorName, 'TfL');
      expect(copied.minutes, 20);
      expect(copied.stops, 4);
    },
  );

  testWidgets(
    'TransitJourneyCard renders a regional-rail leg with its '
    'supplied lineColor',
    (tester) async {
      await tester.pumpWidget(
        _TestApp(
          child: TransitJourneyCard.fromJson(const {
            'recommended': true,
            'tag': 'Direct',
            'from': "King's Cross St. Pancras",
            'to': 'Oxford Circus',
            'depart': '9:00',
            'arrive': '9:12',
            'duration': 12,
            'changes': 0,
            'fare': '2.80',
            'crowd': 'Some seats',
            'legs': [
              {
                'type': 'ride',
                'line': 'regional-rail',
                'from': "King's Cross St. Pancras",
                'to': 'Oxford Circus',
                'mins': 12,
                'lineColor': '0019A8',
                'lineLabel': 'Victoria',
                'operatorName': 'TfL',
              },
            ],
          }),
        ),
      );

      expect(find.text('TfL Victoria · 12m'), findsOneWidget);
      expect(find.textContaining('TfL Victoria · 12 min'), findsOneWidget);

      final chipBox = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('TfL Victoria · 12m'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (chipBox.decoration as BoxDecoration?)?.color,
        const Color(0xFF0019A8),
      );
    },
  );

  testWidgets(
    'TransitJourneyCard keeps bart-red branded even with a bogus lineColor',
    (tester) async {
      await tester.pumpWidget(
        _TestApp(
          child: TransitJourneyCard.fromJson(const {
            'recommended': true,
            'tag': 'Direct',
            'from': 'Downtown Berkeley',
            'to': 'SFO',
            'depart': '9:05',
            'arrive': '10:03',
            'duration': 58,
            'changes': 0,
            'fare': '11.95',
            'crowd': 'Some seats',
            'legs': [
              {
                'type': 'ride',
                'line': 'bart-red',
                'from': 'Downtown Berkeley',
                'to': 'SFO',
                'mins': 58,
                'stops': 18,
                'lineColor': '00FF00',
              },
            ],
          }),
        ),
      );

      final chipBox = tester.widget<Container>(
        find
            .ancestor(
              of: find.text('BART Red · 58m'),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (chipBox.decoration as BoxDecoration?)?.color,
        lineFor('bart-red').color,
      );
    },
  );

  test('TransitDeparture.fromJson parses lineColor', () {
    final departure = TransitDeparture.fromJson(const {
      'line': 'regional-bus',
      'dest': 'Airport',
      'mins': 6,
      'lineColor': 'E8B62C',
    });

    expect(departure.lineColorHex, 'E8B62C');
    expect(departure.resolvedLine.color, const Color(0xFFE8B62C));
  });

  testWidgets(
    'TransitDeparturesCard renders regional-bus departures with the live '
    'lineColor',
    (tester) async {
      await tester.pumpWidget(
        _TestApp(
          child: TransitDeparturesCard.fromJson(const {
            'station': 'Downtown Transit Center',
            'live': true,
            'list': [
              {
                'line': 'regional-bus',
                'dest': 'Airport',
                'mins': 6,
                'lineColor': 'E8B62C',
              },
            ],
          }),
        ),
      );

      final bullet = tester.widget<BayHopLineBullet>(
        find.byType(BayHopLineBullet),
      );
      expect(bullet.color, const Color(0xFFE8B62C));
    },
  );

  test('LiveTransitDeparturesBoard.fromJson routes explicit source global', () {
    final board = LiveTransitDeparturesBoard.fromJson(const {
      'source': 'global',
      'stopName': "King's Cross St. Pancras",
      'lat': 51.5308,
      'lng': -0.1238,
      'radiusMeters': 500,
      'lineFilter': 'Victoria',
    });

    expect(board.request.source, LiveDeparturesSource.global);
    expect(board.request.stopName, "King's Cross St. Pancras");
    expect(board.request.lat, 51.5308);
    expect(board.request.lng, -0.1238);
    expect(board.request.radiusMeters, 500);
    expect(board.request.lineFilter, 'Victoria');
    expect(board.displayName, "King's Cross St. Pancras");
  });

  test(
    'LiveTransitDeparturesBoard.fromJson infers global from stopName alone',
    () {
      final board = LiveTransitDeparturesBoard.fromJson(const {
        'stopName': 'Shibuya Station',
      });

      expect(board.request.source, LiveDeparturesSource.global);
      expect(board.request.stopName, 'Shibuya Station');
    },
  );

  test(
    'LiveTransitDeparturesBoard.fromJson infers global from lat/lng alone',
    () {
      final board = LiveTransitDeparturesBoard.fromJson(const {
        'lat': 35.6595,
        'lng': 139.7005,
      });

      expect(board.request.source, LiveDeparturesSource.global);
      expect(board.request.lat, 35.6595);
      expect(board.request.lng, 139.7005);
    },
  );

  test(
    'LiveTransitDeparturesBoard.fromJson routes stationAbbr payloads to bart',
    () {
      final board = LiveTransitDeparturesBoard.fromJson(const {
        'stationAbbr': 'EMBR',
        'stationName': 'Embarcadero',
      });

      expect(board.request.source, LiveDeparturesSource.bart);
      expect(board.request.stationAbbr, 'EMBR');
      expect(board.displayName, 'Embarcadero');
    },
  );

  test(
    'LiveTransitDeparturesBoard.fromJson routes agency payloads to sf511',
    () {
      final board = LiveTransitDeparturesBoard.fromJson(const {
        'agency': 'SF',
        'stopCode': '15184',
      });

      expect(board.request.source, LiveDeparturesSource.sf511);
      expect(board.request.agency, 'SF');
      expect(board.request.stopCode, '15184');
    },
  );

  test(
    'LiveTransitDeparturesBoard.fromJson defaults empty payloads to BART '
    'EMBR',
    () {
      final board = LiveTransitDeparturesBoard.fromJson(const {});

      expect(board.request.source, LiveDeparturesSource.bart);
      expect(board.request.stationAbbr, 'EMBR');
    },
  );

  group('LiveTransitDeparturesBoard lifecycle-aware polling', () {
    testWidgets('stops polling while backgrounded and resumes on foreground', (
      tester,
    ) async {
      final client = _CountingDeparturesClient();

      await tester.pumpWidget(
        _TestApp(
          child: LiveTransitDeparturesBoard(
            request: const LiveDeparturesRequest.bart(stationAbbr: 'EMBR'),
            client: client,
          ),
        ),
      );
      await tester.pump();
      expect(client.fetchCount, 1);

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.paused,
      );
      await tester.pump(const Duration(seconds: 61));
      expect(client.fetchCount, 1);

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pump();
      expect(client.fetchCount, 2);

      await tester.pump(const Duration(seconds: 31));
      expect(client.fetchCount, 3);

      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  testWidgets(
    'LiveTransitDeparturesBoard shows a warning note on global fetch failure',
    (tester) async {
      await tester.pumpWidget(
        _TestApp(
          child: LiveTransitDeparturesBoard(
            request: const LiveDeparturesRequest.global(
              stopName: "King's Cross St. Pancras",
              lat: 51.5308,
              lng: -0.1238,
            ),
            displayName: "King's Cross St. Pancras",
            client: _FailingGlobalDeparturesClient(),
          ),
        ),
      );

      await tester.pump();

      expect(find.byType(TransitNoteCard), findsOneWidget);
      expect(find.byType(TransitDeparturesCard), findsNothing);
      expect(find.textContaining('Could not reach'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF4FB0E8),
          brightness: Brightness.dark,
        ),
      ),
      home: Scaffold(body: Center(child: child)),
    );
  }
}

class _FakeSurfaceContext implements SurfaceContext {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('SurfaceContext should not be used');
}

class _FailingBartDeparturesClient extends BartDeparturesClient {
  @override
  Future<LiveDepartureBoard> fetchDepartures(String stationAbbr) async {
    throw const BartDeparturesException('demo key unavailable');
  }

  @override
  void close() {}
}

class _FailingGlobalDeparturesClient extends LiveDeparturesClient {
  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) async {
    throw const LiveDeparturesException('No transit stops found nearby');
  }

  @override
  void close() {}
}

class _CountingDeparturesClient extends LiveDeparturesClient {
  int fetchCount = 0;

  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) async {
    fetchCount += 1;
    return const LiveDepartureBoard(
      station: 'Embarcadero',
      departures: [
        LiveDeparture(line: 'bart-yellow', destination: 'SFO', minutes: 4),
      ],
    );
  }

  @override
  void close() {}
}

class _CachedThenFailingBartDeparturesClient extends BartDeparturesClient {
  var _calls = 0;

  @override
  Future<LiveDepartureBoard> fetchDepartures(String stationAbbr) async {
    _calls += 1;
    if (_calls == 1) {
      return const LiveDepartureBoard(
        station: 'Walnut Creek',
        departures: [
          LiveDeparture(
            line: 'bart-yellow',
            destination: 'Antioch',
            minutes: 4,
          ),
        ],
      );
    }

    throw const BartDeparturesException('network unavailable');
  }

  @override
  void close() {}
}
