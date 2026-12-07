import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/itinerary_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

void main() {
  ItineraryController seeded() => ItineraryController()
    ..addFromAction({
      'title': 'Coffee',
      'address': 'Oakland, CA',
      'latitude': 37.806,
      'longitude': -122.27,
    })
    ..addFromAction({'title': 'Museum', 'address': 'Oakland, CA'})
    ..addFromAction({'title': 'Park'});

  Future<void> openSheet(
    WidgetTester tester, {
    required ItineraryController controller,
    MapFocusController? mapFocus,
    VoidCallback? onRoute,
    ValueChanged<ItineraryStop>? onDirections,
  }) async {
    await pumpApp(
      tester,
      Builder(
        builder: (ctx) => ElevatedButton(
          onPressed: () => showItinerarySheet(
            ctx,
            controller: controller,
            mapFocus: mapFocus,
            onRoute: onRoute,
            onDirections: onDirections,
          ),
          child: const Text('Open'),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  testWidgets('lists stops, supports undo remove, reorder, and confirm clear', (
    tester,
  ) async {
    final c = seeded();
    addTearDown(c.dispose);
    await openSheet(tester, controller: c);

    expect(find.byKey(const ValueKey('itinerary-sheet')), findsOneWidget);
    expect(find.text('3 stops'), findsOneWidget);
    expect(find.text('3h'), findsOneWidget);

    await tester.tap(find.byTooltip('Remove').at(1));
    await tester.pumpAndSettle();
    expect(c.value.map((s) => s.title), ['Coffee', 'Park']);
    expect(find.text('Removed Museum'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(c.value.map((s) => s.title), ['Coffee', 'Museum', 'Park']);

    await tester.drag(
      find.byIcon(PhosphorIconsRegular.dotsSixVertical).first,
      const Offset(0, 160),
    );
    await tester.pumpAndSettle();
    expect(c.value.map((s) => s.title).first, isNot('Coffee'));

    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(c.value, hasLength(3));

    await tester.tap(find.text('Clear').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear').last);
    await tester.pumpAndSettle();
    expect(c.value, isEmpty);
    expect(find.textContaining('Save stops from Explore'), findsOneWidget);
  });

  testWidgets(
    'directions, map focus, and route trip close sheet and fire callbacks',
    (
      tester,
    ) async {
      final c = seeded();
      final focus = MapFocusController();
      addTearDown(() {
        c.dispose();
        focus.dispose();
      });
      ItineraryStop? dirStop;
      var routed = false;

      await openSheet(
        tester,
        controller: c,
        mapFocus: focus,
        onDirections: (s) => dirStop = s,
        onRoute: () => routed = true,
      );
      expect(find.byTooltip('Directions'), findsOneWidget);
      await tester.tap(find.byTooltip('Directions'));
      await tester.pumpAndSettle();
      expect(dirStop?.title, 'Coffee');
      expect(find.byKey(const ValueKey('itinerary-sheet')), findsNothing);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Coffee'));
      await tester.pumpAndSettle();
      expect(focus.value?.target.latitude, 37.806);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('itinerary-route-trip')));
      await tester.pumpAndSettle();
      expect(routed, isTrue);
      expect(find.byKey(const ValueKey('itinerary-sheet')), findsNothing);
    },
  );
}
