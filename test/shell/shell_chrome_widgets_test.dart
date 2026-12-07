import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/shell/generation_progress.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell/surface_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  group('ItineraryBadge', () {
    testWidgets('hidden when empty, shows count/hops on add, opens on tap', (
      tester,
    ) async {
      final controller = ItineraryController();
      addTearDown(controller.dispose);
      var taps = 0;

      await pumpApp(
        tester,
        Center(
          child: ItineraryBadge(controller: controller, onTap: () => taps++),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity,
        0,
      );
      await tester.tap(
        find.byKey(const ValueKey('itinerary-badge')),
        warnIfMissed: false,
      );
      expect(taps, 0);

      controller.addFromAction({'title': 'A'});
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);

      controller.addFromAction({'title': 'B'});
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('itinerary-badge')));
      expect(taps, 1);
    });
  });

  group('GenerationProgress', () {
    test('derives phases from raw response text', () {
      expect(generationPhaseFor(''), 'Thinking…');
      expect(generationPhaseFor('  \n\t'), 'Thinking…');
      expect(generationPhaseFor('plain text'), 'Thinking…');
      expect(
        generationPhaseFor('prefix createSurface suffix'),
        'Designing your cards…',
      );
      expect(
        generationPhaseFor('createSurface "component"'),
        'Building card 1…',
      );
      expect(
        generationPhaseFor(
          'createSurface "component" "component" "component"',
        ),
        'Building card 3…',
      );
    });

    testWidgets('updates phase while preserving child', (tester) async {
      final live = ValueNotifier<String>('');
      addTearDown(live.dispose);
      await pumpApp(
        tester,
        GenerationProgress(liveResponse: live, child: const Text('skeleton')),
      );
      expect(find.text('Thinking…'), findsOneWidget);
      expect(find.text('skeleton'), findsOneWidget);

      live.value = 'createSurface';
      await tester.pump();
      expect(find.text('Designing your cards…'), findsOneWidget);

      live.value = 'createSurface "component"';
      await tester.pump();
      expect(find.text('Building card 1…'), findsOneWidget);
      expect(find.text('skeleton'), findsOneWidget);
    });
  });

  group('SurfaceMotionController', () {
    testWidgets('tracks sheet settle timer, camera motion, and dispose', (
      tester,
    ) async {
      final c = SurfaceMotionController();
      addTearDown(c.dispose);
      expect(c.value, isFalse);

      c.bumpSheetMotion();
      expect(c.value, isTrue);
      await tester.pump(const Duration(milliseconds: 100));
      c.bumpSheetMotion();
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.value, isTrue);
      await tester.pump(const Duration(milliseconds: 100));
      expect(c.value, isFalse);

      c
        ..setCameraMoving(moving: true)
        ..bumpSheetMotion();
      await tester.pump(const Duration(milliseconds: 300));
      expect(c.value, isTrue);
      c.setCameraMoving(moving: false);
      expect(c.value, isFalse);

      SurfaceMotionController()
        ..bumpSheetMotion()
        ..dispose();
    });
  });

  testWidgets('GenUiErrorCard config error hides retry button', (tester) async {
    const msg = 'Missing INCEPTION_API_KEY.';
    await pumpApp(
      tester,
      GenUiErrorCard(
        error: const GenUiTurnError(
          kind: GenUiTurnErrorKind.config,
          message: msg,
        ),
        onRetry: () {},
      ),
    );
    expect(find.text('Missing API key'), findsOneWidget);
    expect(find.byKey(const ValueKey('genui-error-retry')), findsNothing);
    expect(find.text(msg), findsOneWidget);
  });
}
