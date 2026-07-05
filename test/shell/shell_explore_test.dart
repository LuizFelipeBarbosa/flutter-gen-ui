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
    testWidgets('mode toggle swaps to explore content and hint', (
      tester,
    ) async {
      await setPhoneSize(tester);
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);

      expect(find.text('TRY EXPLORING'), findsNothing);

      await switchToExplore(tester);
      await raiseSheet(tester);

      expect(find.text('TRY EXPLORING'), findsOneWidget);
      // The intro summary card was removed to keep the compact sheet lean.
      expect(find.text('Bay Area Explorer'), findsNothing);

      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('shell-search-field')),
      );
      expect(field.decoration!.hintText, 'Explore food, views, vibes…');
    });

    testWidgets('navigation chips send expected prompts', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness();
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('Food'));
      await pumpUntilShell(
        tester,
        () => harness.exploreModel.promptLog.isNotEmpty,
      );

      expect(
        harness.exploreModel.promptLog.first,
        contains(
          'Request: Explore food stops, snack crawls, and coffee nearby.',
        ),
      );
      expect(harness.transitModel.promptLog, isEmpty);
    });

    testWidgets('remix chips send current result prompts', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [_summarySurface('s1', 'Nearby branch')],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('Nearby'));
      await pumpUntilShell(
        tester,
        () => find.text('More scenic').evaluate().isNotEmpty,
      );

      await tester.ensureVisible(find.text('More scenic'));
      await tester.tap(find.text('More scenic'));
      await pumpUntilShell(
        tester,
        () => harness.exploreModel.promptLog.length >= 2,
      );

      final prompt = harness.exploreModel.promptLog[1];
      expect(prompt, contains('Remix the current Explore result/request'));
      expect(
        prompt,
        contains('Find nearby mini adventures and grounded places.'),
      );
      expect(prompt, contains('Make it more scenic'));
    });

    testWidgets('back renders an earlier generated surface', (tester) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [
          _summarySurface('s1', 'First branch'),
          _summarySurface('s2', 'Second branch'),
        ],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('Nearby'));
      await pumpUntilShell(
        tester,
        () => find.text('First branch').evaluate().isNotEmpty,
      );

      await tester.ensureVisible(find.text('Food'));
      await tester.tap(find.text('Food'));
      await pumpUntilShell(
        tester,
        () => find.text('Second branch').evaluate().isNotEmpty,
      );
      // ensureVisible left the lazy chip strip scrolled; slow-drag it back
      // (no fling) so its first item (the Back button) is rebuilt and fully
      // on-screen.
      await tester.timedDrag(
        find.text('Nearby'),
        const Offset(400, 0),
        const Duration(milliseconds: 600),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump(const Duration(milliseconds: 200));
      await pumpUntilShell(
        tester,
        () => find.byTooltip('Back').evaluate().isNotEmpty,
      );

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      expect(find.text('First branch'), findsOneWidget);
      expect(find.text('Second branch'), findsNothing);
    });

    testWidgets('ExploreAdventurePlan bulk-adds stops in order', (
      tester,
    ) async {
      await setPhoneSize(tester);
      final harness = ShellHarness(
        exploreResponses: [_adventureSurface],
      );
      addTearDown(harness.dispose);
      await harness.pump(tester);
      await switchToExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('One Shot'));
      await pumpUntilShell(
        tester,
        () => find.text('Add all').evaluate().isNotEmpty,
      );

      await tester.ensureVisible(find.text('Add all'));
      await tester.tap(find.text('Add all'));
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
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"ExploreSummary","title":"$title","summary":"Pick the next branch."}]}}
]
```
''';
}

const _adventureSurface =
    '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"adv","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"adv","components":[{"id":"root","component":"ExploreAdventurePlan","title":"One-shot test","summary":"A complete preview.","durationLabel":"3h","priceLabel":"Free","transitHint":"BART + walking","stops":[{"title":"Coffee Stop","category":"Coffee","durationMinutes":30},{"title":"Coffee Stop","category":"Coffee","durationMinutes":30},{"title":"View Stop","category":"Views","durationMinutes":45},{"title":"Museum Stop","category":"Culture","durationMinutes":60}]}]}}
]
```
''';
