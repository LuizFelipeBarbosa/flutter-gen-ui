import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_game_widgets.dart';
import 'package:bayhop/genui/creative_catalog_widgets.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';
import '../support/fakes.dart';

void main() {
  testWidgets('SectionCard nests children and toggles collapse locally', (
    t,
  ) async {
    final catalog = buildExploreCatalog();
    final resp = a2uiResponse('sec-1', const [
      {
        'id': 'root',
        'component': 'SectionCard',
        'title': 'Insider tips',
        'badge': 'Local',
        'tone': 'ai',
        'collapsible': true,
        'initiallyExpanded': false,
        'children': ['tip'],
      },
      {'id': 'tip', 'component': 'Text', 'text': 'Board at the front car.'},
    ]);
    await pumpSurfaceFromA2ui(t, catalog: catalog, response: resp);

    expect(find.text('Insider tips'), findsOneWidget);
    expect(find.text('Board at the front car.'), findsNothing);

    await t.tap(find.text('Insider tips'));
    await t.pumpAndSettle();
    expect(find.text('Board at the front car.'), findsOneWidget);
  });

  testWidgets('ComparisonMatrix renders criteria and dispatches pick action', (
    t,
  ) async {
    String? actionName;
    JsonMap? payload;
    await pumpApp(
      t,
      SingleChildScrollView(
        child: ComparisonMatrix(
          title: 'BART vs. Ferry',
          recommendation: 'Ferry wins for views.',
          options: const [
            ComparisonOption(
              label: 'BART',
              badge: 'Fastest',
              highlight: true,
              query: 'Plan BART trip to Oakland',
              actionName: 'follow_up',
            ),
            ComparisonOption(
              label: 'Ferry',
              badge: 'Scenic',
              query: 'Plan Ferry trip to Oakland',
              actionName: 'follow_up',
            ),
          ],
          rows: const [
            ComparisonRowData(label: 'Time', values: ['14 min', '25 min']),
            ComparisonRowData(label: 'Vibe', values: ['Tunnel', 'Open deck']),
          ],
          onAction: (n, d) {
            actionName = n;
            payload = d;
          },
        ),
      ),
    );

    expect(find.text('BART vs. Ferry'), findsOneWidget);
    expect(find.text('Open deck'), findsOneWidget);
    expect(find.text('Ferry wins for views.'), findsOneWidget);

    await t.tap(find.text('Pick Ferry'));
    await t.pump();
    expect(actionName, 'follow_up');
    expect(payload?['query'], 'Plan Ferry trip to Oakland');
  });

  testWidgets('QuickBuilderCard toggles chips, updates DataModel, submits', (
    t,
  ) async {
    final model = InMemoryDataModel();
    addTearDown(model.dispose);
    final dc = DataContext(model, DataPath.root);
    String? action;
    JsonMap? payload;

    await pumpApp(
      t,
      SingleChildScrollView(
        child: QuickBuilderCard(
          title: 'Build your night',
          dataContext: dc,
          dataPath: '/builder',
          groups: const [
            QuickBuilderGroup(
              id: 'vibe',
              label: 'Vibe',
              multiSelect: true,
              options: ['Cafes', 'Views', 'Music'],
            ),
            QuickBuilderGroup(
              id: 'pace',
              label: 'Pace',
              options: ['Chill', 'Fast'],
            ),
          ],
          slider: const QuickBuilderSlider(
            id: 'hours',
            label: 'Duration',
            min: 1,
            max: 5,
            initial: 3,
            unit: 'hr',
          ),
          onAction: (n, d) {
            action = n;
            payload = d;
          },
        ),
      ),
    );

    await t.tap(find.text('Views'));
    await t.pump();
    await t.tap(find.text('Fast'));
    await t.pump();

    expect(model.getValue<Object?>(DataPath('/builder/pace')), ['Fast']);
    expect(model.getValue<Object?>(DataPath('/builder/vibe')), ['Views']);

    await t.tap(find.text('Build my plan'));
    await t.pump();
    expect(action, 'build_custom_plan');
    expect(payload?['query'], contains('Views'));
    expect(payload?['query'], contains('Fast'));
    expect(payload?['query'], contains('3 hr'));
  });

  testWidgets('InteractiveGameCard supports 3x3 Bingo, Trivia, and Clues', (
    t,
  ) async {
    // 1. 3x3 Transit Bingo detects a completed row locally.
    await pumpApp(
      t,
      SingleChildScrollView(
        child: InteractiveGameCard(
          gameType: 'transit_bingo',
          title: 'BART Bingo',
          checkpoints: [
            for (var i = 1; i <= 9; i++) GameCheckpointDraft(label: 'Tile $i'),
          ],
          onAction: (_, _) {},
        ),
      ),
    );

    expect(find.textContaining('BINGO!'), findsNothing);
    await t.tap(find.text('Tile 1'));
    await t.tap(find.text('Tile 2'));
    await t.tap(find.text('Tile 3'));
    await t.pump();
    expect(find.textContaining('BINGO!'), findsOneWidget);

    // 2. Trivia scores answers locally with explanation reveal.
    await pumpApp(
      t,
      SingleChildScrollView(
        child: InteractiveGameCard(
          gameType: 'trivia',
          title: 'SF Transit Trivia',
          checkpoints: const [GameCheckpointDraft(label: 'Complete quiz')],
          questions: const [
            GameTriviaQuestion(
              question: 'Which BART line goes directly to SFO from Berkeley?',
              choices: ['Red', 'Green', 'Blue'],
              correctIndex: 0,
              explanation: 'Red runs Richmond to Millbrae via SFO.',
            ),
          ],
          onAction: (_, _) {},
        ),
      ),
    );

    expect(find.text('Score: 0 / 1'), findsOneWidget);
    await t.tap(find.text('Red'));
    await t.pump();
    expect(find.text('Score: 1 / 1'), findsOneWidget);
    expect(find.text('Quiz complete!'), findsOneWidget);
    expect(find.textContaining('Richmond to Millbrae'), findsOneWidget);

    // 3. Mystery Station reveals clues progressively then answer.
    await pumpApp(
      t,
      SingleChildScrollView(
        child: InteractiveGameCard(
          gameType: 'mystery_station',
          title: 'Guess the Stop',
          checkpoints: const [GameCheckpointDraft(label: 'Visit stop')],
          clues: const ['Near the bay', 'Has a famous clock tower'],
          answer: 'Ferry Building',
          onAction: (_, _) {},
        ),
      ),
    );

    expect(find.text('Near the bay'), findsOneWidget);
    expect(find.text('Has a famous clock tower'), findsNothing);
    await t.tap(find.text('Reveal clue 2'));
    await t.pump();
    expect(find.text('Has a famous clock tower'), findsOneWidget);
    await t.tap(find.text('Reveal answer'));
    await t.pump();
    expect(find.textContaining('Ferry Building'), findsOneWidget);
  });

  testWidgets('MapSpotlight focuses camera when user taps a resolved pin', (
    t,
  ) async {
    final focus = MapFocusController();
    final overlay = MapPlaceOverlayController();
    final places = FakePlacesClient(
      results: const [
        PlaceResult(
          id: 'p1',
          displayName: 'Ferry Building',
          latitude: 37.7955,
          longitude: -122.3937,
        ),
      ],
    );
    addTearDown(() {
      focus.dispose();
      overlay.dispose();
      places.close();
    });

    await pumpApp(
      t,
      MapFocusScope(
        controller: focus,
        child: MapPlaceOverlayScope(
          controller: overlay,
          child: PlacesScope(
            client: places,
            child: const MapSpotlight(
              title: 'Waterfront',
              pins: [
                MapSpotlightPin(
                  label: 'Ferry Building',
                  placeQuery: 'Ferry Building, San Francisco',
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    await t.tap(find.text('Ferry Building'));
    await t.pump();
    expect(focus.value?.target.latitude, closeTo(37.7955, 0.001));
    expect(focus.value?.zoom, 15.5);
  });
}
