import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpBadge(
    WidgetTester tester,
    ItineraryController controller, {
    VoidCallback? onTap,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ItineraryBadge(
              controller: controller,
              onTap: onTap ?? () {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('is hidden and untappable while the itinerary is empty', (
    tester,
  ) async {
    final controller = ItineraryController();
    addTearDown(controller.dispose);
    var tapped = false;

    await pumpBadge(tester, controller, onTap: () => tapped = true);
    await tester.pumpAndSettle();

    final opacity = tester.widget<AnimatedOpacity>(
      find.byType(AnimatedOpacity),
    );
    expect(opacity.opacity, 0);

    await tester.tap(
      find.byKey(const ValueKey('itinerary-badge')),
      warnIfMissed: false,
    );
    expect(tapped, isFalse);
  });

  testWidgets('shows the stop count, hops on add, and settles', (
    tester,
  ) async {
    final controller = ItineraryController()..addFromAction({'title': 'A'});
    addTearDown(controller.dispose);

    await pumpBadge(tester, controller);
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);

    controller.addFromAction({'title': 'B'});
    await tester.pump();
    // The hop animation is finite, so the tree settles cleanly.
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('tapping opens the itinerary', (tester) async {
    final controller = ItineraryController()..addFromAction({'title': 'A'});
    addTearDown(controller.dispose);
    var tapped = false;

    await pumpBadge(tester, controller, onTap: () => tapped = true);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('itinerary-badge')));
    expect(tapped, isTrue);
  });
}
