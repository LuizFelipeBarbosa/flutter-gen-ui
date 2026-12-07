import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'shell_test_harness.dart';

void main() {
  void setPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(840, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  Future<void> toExplore(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('shell-mode-explore')));
    await tester.pump();
  }

  String expCard(String id, String title) => a2uiResponse(id, [
    {
      'id': 'root',
      'component': 'GeneratedExperienceCard',
      'title': title,
      'description': 'Pick the next branch.',
      'query': 'continue',
    },
  ]);

  group('shell explore mode', () {
    testWidgets('boot restores a stored Explore session without re-querying', (
      tester,
    ) async {
      setPhone(tester);
      final h = ShellHarness(
        exploreSession: StoredExploreSession(
          cityKey: shellTestCity.cityKey,
          latestRequest: 'Stored SF overview',
          history: [
            const ModelMessage.user('stored overview'),
            ModelMessage.model(expCard('saved', 'Saved guide')),
          ],
        ),
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      await toExplore(tester);
      await tester.pump();

      expect(h.exploreModel.promptLog, isEmpty);
      expect(find.text('Saved guide'), findsOneWidget);
    });

    testWidgets(
      'auto-generates overview, sends nav/remix prompts, and navigates back',
      (
        tester,
      ) async {
        setPhone(tester);
        final h = ShellHarness(
          exploreResponses: [
            expCard('s0', 'Overview branch'),
            expCard('s1', 'First branch'),
            expCard('s2', 'Second branch'),
            expCard('s3', 'Cheaper branch'),
          ],
        );
        addTearDown(h.dispose);
        await h.pump(tester);
        expect(h.exploreModel.promptLog, isEmpty);

        await toExplore(tester);
        await pumpUntil(
          tester,
          () => find.text('Overview branch').evaluate().isNotEmpty,
        );
        expect(h.exploreModel.promptLog, hasLength(1));
        final p0 = h.exploreModel.promptLog.single;
        expect(
          p0,
          contains('personalized Explore overview for San Francisco, US'),
        );
        expect(p0, contains('Weather in city: 18C rain.'));
        expect(p0, contains('Grounding:'));

        await raiseSheet(tester);
        expect(find.text('TRY EXPLORING'), findsNothing);
        final field = tester.widget<TextField>(
          find.byKey(const ValueKey('shell-search-field')),
        );
        expect(field.decoration!.hintText, 'Explore San Francisco…');
        expect(find.byKey(const ValueKey('explore-city-pill')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('explore-tune-button')),
          findsOneWidget,
        );

        await tester.tap(find.text('One Shot'));
        await pumpUntil(
          tester,
          () => find.text('First branch').evaluate().isNotEmpty,
        );
        expect(
          h.exploreModel.promptLog[1],
          contains('Build a one shot transit-friendly adventure'),
        );
        expect(h.transitModel.promptLog, isEmpty);

        await tester.tap(find.text('For You'));
        await pumpUntil(
          tester,
          () => find.text('Second branch').evaluate().isNotEmpty,
        );

        await tester.ensureVisible(find.text('Cheaper'));
        await tester.tap(find.text('Cheaper'));
        await pumpUntil(
          tester,
          () => find.text('Cheaper branch').evaluate().isNotEmpty,
        );
        expect(h.exploreModel.promptLog[3], contains('Make it cheaper'));

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Second branch'), findsOneWidget);
      },
    );

    testWidgets('GeneratedItineraryTimeline bulk-adds stops in order', (
      tester,
    ) async {
      setPhone(tester);
      final adventure = a2uiResponse('adv', const [
        {
          'id': 'root',
          'component': 'GeneratedItineraryTimeline',
          'title': 'One-shot test',
          'summary': 'A complete preview.',
          'durationLabel': '3h',
          'budgetLabel': 'Free',
          'transitHint': 'BART + walking',
          'stops': [
            {
              'title': 'Coffee Stop',
              'category': 'Coffee',
              'durationMinutes': 30,
            },
            {
              'title': 'Coffee Stop',
              'category': 'Coffee',
              'durationMinutes': 30,
            },
            {'title': 'View Stop', 'category': 'Views', 'durationMinutes': 45},
            {
              'title': 'Museum Stop',
              'category': 'Culture',
              'durationMinutes': 60,
            },
          ],
        },
      ]);
      final h = ShellHarness(
        exploreResponses: [expCard('s0', 'Overview'), adventure],
      );
      addTearDown(h.dispose);
      await h.pump(tester);
      await toExplore(tester);
      await raiseSheet(tester);

      await tester.tap(find.text('One Shot'));
      await pumpUntil(
        tester,
        () => find.text('Add all stops').evaluate().isNotEmpty,
      );
      await tester.ensureVisible(find.text('Add all stops'));
      await tester.tap(find.text('Add all stops'));
      await tester.pumpAndSettle();

      expect(
        h.itineraryOf(tester).value.map((s) => s.title),
        ['Coffee Stop', 'View Stop', 'Museum Stop'],
      );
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
