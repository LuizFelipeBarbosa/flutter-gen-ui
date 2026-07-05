import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/itinerary_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ItineraryController seededController() {
    return ItineraryController()
      ..addFromAction({
        'title': 'Coffee',
        'address': 'Oakland, CA',
        'latitude': 37.806,
        'longitude': -122.27,
      })
      ..addFromAction({'title': 'Museum', 'address': 'Oakland, CA'})
      ..addFromAction({'title': 'Park'});
  }

  Future<void> pumpAndOpenSheet(
    WidgetTester tester, {
    required ItineraryController controller,
    MapFocusController? mapFocus,
    VoidCallback? onRoute,
    ValueChanged<ItineraryStop>? onDirections,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return Center(
                child: ElevatedButton(
                  onPressed: () => showItinerarySheet(
                    context,
                    controller: controller,
                    mapFocus: mapFocus,
                    onRoute: onRoute,
                    onDirections: onDirections,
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

  testWidgets('lists stops with numbers, count, and duration', (tester) async {
    final controller = seededController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    expect(find.byKey(const ValueKey('itinerary-sheet')), findsOneWidget);
    expect(find.text('3 stops'), findsOneWidget);
    expect(find.text('3h'), findsOneWidget);
    expect(find.text('Coffee'), findsOneWidget);
    expect(find.text('Museum'), findsOneWidget);
    expect(find.text('Park'), findsOneWidget);
  });

  testWidgets('remove shows an undo snackbar that restores the stop in place', (
    tester,
  ) async {
    final controller = seededController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.tap(find.byTooltip('Remove').at(1));
    await tester.pumpAndSettle();

    expect(controller.value.map((stop) => stop.title), ['Coffee', 'Park']);
    expect(find.text('Removed Museum'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(
      controller.value.map((stop) => stop.title),
      ['Coffee', 'Museum', 'Park'],
    );
  });

  testWidgets('clear asks for confirmation before wiping the list', (
    tester,
  ) async {
    final controller = seededController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    expect(find.text('Clear itinerary?'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(controller.value, hasLength(3));

    await tester.tap(find.text('Clear').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear').last);
    await tester.pumpAndSettle();

    expect(controller.value, isEmpty);
    expect(
      find.textContaining('Add places from generated result cards'),
      findsOneWidget,
    );
  });

  testWidgets(
    'directions button closes the sheet and reports the tapped stop',
    (tester) async {
      final controller = seededController();
      addTearDown(controller.dispose);
      ItineraryStop? requested;

      await pumpAndOpenSheet(
        tester,
        controller: controller,
        onDirections: (stop) => requested = stop,
      );

      // Only stops with coordinates offer directions.
      expect(find.byTooltip('Directions'), findsOneWidget);

      await tester.tap(find.byTooltip('Directions'));
      await tester.pumpAndSettle();

      expect(requested?.title, 'Coffee');
      expect(find.byKey(const ValueKey('itinerary-sheet')), findsNothing);
    },
  );

  testWidgets('drag handle reorders stops', (tester) async {
    final controller = seededController();
    addTearDown(controller.dispose);

    await pumpAndOpenSheet(tester, controller: controller);

    final firstHandle = find.byIcon(Icons.drag_indicator_rounded).first;
    await tester.drag(firstHandle, const Offset(0, 160));
    await tester.pumpAndSettle();

    expect(controller.value.map((stop) => stop.title).first, isNot('Coffee'));
    expect(
      controller.value.map((stop) => stop.title),
      containsAll(['Coffee', 'Museum', 'Park']),
    );
  });

  testWidgets('Route this trip closes the sheet and fires the callback', (
    tester,
  ) async {
    final controller = seededController();
    addTearDown(controller.dispose);
    var routed = false;

    await pumpAndOpenSheet(
      tester,
      controller: controller,
      onRoute: () => routed = true,
    );

    await tester.tap(find.byKey(const ValueKey('itinerary-route-trip')));
    await tester.pumpAndSettle();

    expect(routed, isTrue);
    expect(find.byKey(const ValueKey('itinerary-sheet')), findsNothing);
  });

  testWidgets('tapping a stop with coordinates focuses the map and closes', (
    tester,
  ) async {
    final controller = seededController();
    final mapFocus = MapFocusController();
    addTearDown(controller.dispose);
    addTearDown(mapFocus.dispose);

    await pumpAndOpenSheet(
      tester,
      controller: controller,
      mapFocus: mapFocus,
    );

    await tester.tap(find.text('Coffee'));
    await tester.pumpAndSettle();

    expect(mapFocus.value, isNotNull);
    expect(mapFocus.value!.target.latitude, 37.806);
    expect(find.byKey(const ValueKey('itinerary-sheet')), findsNothing);
  });
}
