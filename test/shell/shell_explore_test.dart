import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import 'shell_test_harness.dart';

void main() {
  Future<void> setPhoneSize(WidgetTester tester) async {
    // Wide enough for the lazy chip strip to build the chips the tests tap,
    // but still below the 900dp tablet breakpoint.
    tester.view.physicalSize = const Size(840, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> switchToExplore(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('shell-mode-explore')));
    await tester.pump();
  }

  group('shell explore mode', () {
    testWidgets('boot restores a stored Explore session', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreSession: StoredExploreSession(
          cityKey:
              '${shellTestCity.name}|'
              '${shellTestCity.latitude.toStringAsFixed(3)}|'
              '${shellTestCity.longitude.toStringAsFixed(3)}',
          latestRequest: 'Stored San Francisco overview',
          history: [
            const ModelMessage.user('stored overview request'),
            ModelMessage.model(_summarySurface('saved', 'Saved guide')),
          ],
        ),
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      await switchToExplore(tester);
      await tester.pump();

      expect(harness.exploreModel.promptLog, isEmpty);
      expect(find.text('Saved guide'), findsOneWidget);
    });

    testWidgets('switching to explore auto-generates the overview', (
      tester,
    ) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [_summarySurface('s1', 'Overview branch')],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);

      expect(harness.exploreModel.promptLog, isEmpty);

      await switchToExplore(tester);
      await pumpUntilShell(
        tester,
        () => find.text('Overview branch').evaluate().isNotEmpty,
      );

      expect(harness.exploreModel.promptLog, hasLength(1));
      final prompt = harness.exploreModel.promptLog.single;
      expect(
        prompt,
        contains('personalized Explore overview for San Francisco, US'),
      );
      // The live context travels with the overview request.
      expect(prompt, contains('City: San Francisco, US'));
      expect(prompt, contains('Weather in city: 18C rain.'));
      expect(prompt, contains('Grounding:'));

      // The static intro is only a fallback now; the overview replaced it.
      await raiseSheet(tester);
      expect(find.text('TRY EXPLORING'), findsNothing);

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('shell-search-field')),
      );
      expect(field.decoration!.hintText, 'Explore San Francisco…');

      // The nav strip leads with the city pill and preferences button.
      expect(find.byKey(const ValueKey('explore-city-pill')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('explore-tune-button')),
        findsOneWidget,
      );
    });

    testWidgets('navigation chips send expected prompts', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('One Shot'));
      await pumpUntilShell(
        tester,
        () => harness.exploreModel.promptLog.length >= 2,
      );

      // Index 0 is the automatic overview turn.
      expect(
        harness.exploreModel.promptLog[1],
        contains(
          'Request: Build a one shot transit-friendly adventure in my '
          'selected city.',
        ),
      );
      expect(harness.transitModel.promptLog, isEmpty);
    });

    testWidgets('remix chips send current result prompts', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [
          _summarySurface('s0', 'Overview branch'),
          _summarySurface('s1', 'Nearby branch'),
        ],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('For You'));
      await pumpUntilShell(
        tester,
        () => find.text('Nearby branch').evaluate().isNotEmpty,
      );

      await tester.ensureVisible(find.text('Cheaper'));
      await tester.tap(find.text('Cheaper'));
      await pumpUntilShell(
        tester,
        () => harness.exploreModel.promptLog.length >= 3,
      );

      final prompt = harness.exploreModel.promptLog[2];
      expect(prompt, contains('Remix the current Explore result/request'));
      expect(
        prompt,
        contains('Show personalized exploration ideas for my selected city.'),
      );
      expect(prompt, contains('Make it cheaper'));
    });

    testWidgets('back renders an earlier generated surface', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [
          _summarySurface('s0', 'Overview branch'),
          _summarySurface('s1', 'First branch'),
          _summarySurface('s2', 'Second branch'),
        ],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('One Shot'));
      await pumpUntilShell(
        tester,
        () => find.text('First branch').evaluate().isNotEmpty,
      );

      // Use a chip at the front of the strip so the lazy list never scrolls
      // and the Back button builds at index 0 as soon as it exists.
      await tester.tap(find.text('For You'));
      await pumpUntilShell(
        tester,
        () => find.text('Second branch').evaluate().isNotEmpty,
      );
      await pumpUntilShell(
        tester,
        () => find.byTooltip('Back').evaluate().isNotEmpty,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('First branch'), findsOneWidget);
      expect(find.text('Second branch'), findsNothing);
    });

    testWidgets('GeneratedItineraryTimeline bulk-adds stops in order', (
      tester,
    ) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [
          _summarySurface('s0', 'Overview branch'),
          _adventureSurface,
        ],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('One Shot'));
      await pumpUntilShell(
        tester,
        () => find.text('Add all stops').evaluate().isNotEmpty,
      );

      await tester.ensureVisible(find.text('Add all stops'));
      await tester.tap(find.text('Add all stops'));
      await tester.pump();

      expect(
        harness.itineraryOf(tester).value.map((stop) => stop.title),
        ['Coffee Stop', 'View Stop', 'Museum Stop'],
      );

      // The badge hops to confirm the add and shows the new count. (The
      // adventure card also numbers its stops, so scope to the badge.)
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('itinerary-badge')),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );
    });
  });
}

String _summarySurface(String surfaceId, String title) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"GeneratedExperienceCard","title":"$title","description":"Pick the next branch.","query":"continue"}]}}
]
```
''';
}

const _adventureSurface =
    '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"adv","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"adv","components":[{"id":"root","component":"GeneratedItineraryTimeline","title":"One-shot test","summary":"A complete preview.","durationLabel":"3h","budgetLabel":"Free","transitHint":"BART + walking","stops":[{"title":"Coffee Stop","category":"Coffee","durationMinutes":30},{"title":"Coffee Stop","category":"Coffee","durationMinutes":30},{"title":"View Stop","category":"Views","durationMinutes":45},{"title":"Museum Stop","category":"Culture","durationMinutes":60}]}]}}
]
```
''';
