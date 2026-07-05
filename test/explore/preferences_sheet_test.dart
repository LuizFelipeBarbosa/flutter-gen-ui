import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/preferences_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpAndOpenSheet(
    WidgetTester tester, {
    required ExplorePreferencesController controller,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return Center(
                child: ElevatedButton(
                  onPressed: () => showExplorePreferencesSheet(
                    context,
                    controller: controller,
                  ),
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('toggling an interest chip updates interests', (tester) async {
    final controller = ExplorePreferencesController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.tap(find.text('food'));
    await tester.pumpAndSettle();
    expect(controller.value.interests, ['food']);

    await tester.tap(find.text('food'));
    await tester.pumpAndSettle();
    expect(controller.value.interests, isEmpty);
  });

  testWidgets('tapping a budget segment updates the budget', (tester) async {
    final controller = ExplorePreferencesController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    final segmentedButton = tester.widget<SegmentedButton<ExploreBudget>>(
      find.byType(SegmentedButton<ExploreBudget>),
    );
    segmentedButton.onSelectionChanged!({ExploreBudget.medium});
    await tester.pumpAndSettle();

    expect(controller.value.budget, ExploreBudget.medium);
  });

  testWidgets('tapping the selected mood clears it', (tester) async {
    final controller = ExplorePreferencesController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.scrollUntilVisible(find.text('cozy'), 200);
    await tester.tap(find.text('cozy'));
    await tester.pumpAndSettle();
    expect(controller.value.mood, 'cozy');

    await tester.tap(find.text('cozy'));
    await tester.pumpAndSettle();
    expect(controller.value.mood, isNull);
  });

  testWidgets('user-mode chip sets an override and tap-again clears it', (
    tester,
  ) async {
    final controller = ExplorePreferencesController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.scrollUntilVisible(find.text('Visiting'), 200);
    await tester.tap(find.text('Visiting'));
    await tester.pumpAndSettle();
    expect(controller.value.userModeOverride, ExploreUserMode.visiting);

    await tester.tap(find.text('Visiting'));
    await tester.pumpAndSettle();
    expect(controller.value.userModeOverride, isNull);
  });

  testWidgets('Reset all restores const ExplorePreferences()', (
    tester,
  ) async {
    final controller = ExplorePreferencesController(
      const ExplorePreferences(interests: ['food'], mood: 'cozy'),
    );
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.tap(find.text('Reset all'));
    await tester.pumpAndSettle();

    expect(controller.value.isEmpty, isTrue);
  });
}
