import 'package:bayhop/explore/explore_itinerary_edit_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders move, remove, and replace as a read-only diff', (
    tester,
  ) async {
    final controller = ItineraryController()
      ..replaceAll(const [
        ItineraryStop(localId: 'museum', title: 'Museum'),
        ItineraryStop(localId: 'cafe', title: 'Cafe'),
        ItineraryStop(localId: 'park', title: 'Park'),
      ]);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(
        controller: controller,
        child: ItineraryEditProposal(
          summary: 'This order cuts backtracking.',
          operations: _operations,
          onAction: (_, _) {},
        ),
      ),
    );

    final museum = tester.widget<Text>(find.text('Museum'));
    final park = tester.widget<Text>(find.text('Park'));
    final gallery = tester.widget<Text>(find.text('Gallery'));
    expect(museum.style?.decoration, TextDecoration.lineThrough);
    expect(park.style?.decoration, TextDecoration.lineThrough);
    expect(gallery.style?.color, BayHopColors.aiPurple);
    expect(gallery.style?.fontWeight, FontWeight.w700);

    final movedCafe = find.text('Cafe').last;
    expect(
      tester.getTopLeft(movedCafe).dy,
      lessThan(tester.getTopLeft(find.text('Gallery')).dy),
    );
    expect(find.text('Apply changes'), findsOneWidget);

    // Computing the preview must never mutate the saved itinerary.
    expect(
      controller.value.map((stop) => stop.title),
      ['Museum', 'Cafe', 'Park'],
    );
  });

  testWidgets('without an itinerary renders a disabled proposal', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        child: ItineraryEditProposal(
          summary: 'This order avoids a transfer.',
          operations: _operations,
          onAction: (_, _) {},
        ),
      ),
    );

    expect(find.text('This order avoids a transfer.'), findsOneWidget);
    expect(
      find.text('These suggestions no longer match your itinerary'),
      findsOneWidget,
    );
    expect(find.text('Apply changes'), findsNothing);
  });

  testWidgets('nonmatching operations render a disabled proposal', (
    tester,
  ) async {
    final controller = ItineraryController()
      ..addStop(const ItineraryStop(localId: 'harbor', title: 'Harbor'));
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _wrap(
        controller: controller,
        child: ItineraryEditProposal(
          summary: 'This order reduces walking.',
          operations: const [
            {
              'op': 'move',
              'targetTitle': 'Missing stop',
              'newIndex': 0,
            },
          ],
          onAction: (_, _) {},
        ),
      ),
    );

    expect(
      find.text('These suggestions no longer match your itinerary'),
      findsOneWidget,
    );
    expect(find.text('Apply changes'), findsNothing);
  });

  testWidgets('Apply dispatches the raw operations for live resolution', (
    tester,
  ) async {
    final controller = ItineraryController()
      ..replaceAll(const [
        ItineraryStop(localId: 'museum', title: 'Museum'),
        ItineraryStop(localId: 'cafe', title: 'Cafe'),
        ItineraryStop(localId: 'park', title: 'Park'),
      ]);
    addTearDown(controller.dispose);
    String? actionName;
    Map<String, Object?>? actionContext;

    await tester.pumpWidget(
      _wrap(
        controller: controller,
        child: ItineraryEditProposal(
          summary: 'This order cuts backtracking.',
          operations: _operations,
          onAction: (name, context) {
            actionName = name;
            actionContext = context;
          },
        ),
      ),
    );
    await tester.tap(find.text('Apply changes'));

    expect(actionName, 'apply_itinerary_edits');
    expect(actionContext?['operations'], _operations);
    expect(
      controller.value.map((stop) => stop.title),
      ['Museum', 'Cafe', 'Park'],
    );
  });
}

Widget _wrap({
  required Widget child,
  ItineraryController? controller,
}) {
  final content = controller == null
      ? child
      : ItineraryScope(controller: controller, child: child);
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: content),
    ),
  );
}

const List<Map<String, Object?>> _operations = [
  {'op': 'move', 'targetTitle': 'Cafe', 'newIndex': 0},
  {'op': 'remove', 'targetTitle': 'Museum'},
  {
    'op': 'replace',
    'targetTitle': 'Park',
    'replacement': {
      'title': 'Gallery',
      'placeQuery': 'Gallery Oakland',
      'category': 'Art',
      'durationMinutes': 45,
    },
  },
];
