import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ExploreAdventurePlan buildPlan({
    void Function(String, Map<String, Object?>)? onAction,
  }) {
    return ExploreAdventurePlan(
      title: 'Test plan',
      onAction: onAction ?? (_, _) {},
      stops: const [
        ExploreAdventureStop(title: 'Coffee Stop', category: 'Coffee'),
        ExploreAdventureStop(title: 'View Stop', category: 'Views'),
        ExploreAdventureStop(title: 'Museum Stop', category: 'Culture'),
      ],
    );
  }

  Future<void> pumpWithScope(
    WidgetTester tester,
    ItineraryController controller,
    Widget child,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ItineraryScope(
          controller: controller,
          child: Scaffold(body: SingleChildScrollView(child: child)),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('without a scope, add buttons render the plain add icon', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: buildPlan())),
      ),
    );
    await tester.pump();

    expect(find.byTooltip('Add stop'), findsNWidgets(3));
    expect(find.byTooltip('In itinerary'), findsNothing);
    expect(find.text('Add all'), findsOneWidget);
  });

  testWidgets('a saved stop flips its add button to a disabled check', (
    tester,
  ) async {
    final controller = ItineraryController()
      ..addFromAction({'title': 'View Stop', 'category': 'Views'});
    addTearDown(controller.dispose);

    await pumpWithScope(tester, controller, buildPlan());
    await tester.pumpAndSettle();

    expect(find.byTooltip('Add stop'), findsNWidgets(2));
    expect(find.byTooltip('In itinerary'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('Add all'), findsOneWidget);
  });

  testWidgets('adding a stop live flips its button without a rebuild', (
    tester,
  ) async {
    final controller = ItineraryController();
    addTearDown(controller.dispose);

    await pumpWithScope(tester, controller, buildPlan());
    expect(find.byTooltip('In itinerary'), findsNothing);

    controller.addFromAction({'title': 'Coffee Stop'});
    await tester.pumpAndSettle();

    expect(find.byTooltip('In itinerary'), findsOneWidget);
  });

  testWidgets('Add all flips to All added and disables once every stop is '
      'saved', (tester) async {
    final controller = ItineraryController()
      ..addFromAction({'title': 'Coffee Stop'})
      ..addFromAction({'title': 'View Stop'})
      ..addFromAction({'title': 'Museum Stop'});
    addTearDown(controller.dispose);

    await pumpWithScope(tester, controller, buildPlan());
    await tester.pumpAndSettle();

    expect(find.text('All added'), findsOneWidget);
    expect(find.text('Add all'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('All added'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNull);
  });
}
