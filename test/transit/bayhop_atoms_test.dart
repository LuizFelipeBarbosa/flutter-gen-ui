import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) =>
      Directionality(textDirection: TextDirection.ltr, child: child);

  group('BayHopFrostedSurface', () {
    testWidgets('blurs unconditionally without a motion scope', (tester) async {
      await tester.pumpWidget(
        wrap(
          const BayHopFrostedSurface(child: SizedBox(width: 80, height: 40)),
        ),
      );

      expect(find.byType(BackdropFilter), findsOneWidget);
    });

    testWidgets('drops the blur while the chrome is in motion', (tester) async {
      final motion = SurfaceMotionController();
      addTearDown(motion.dispose);

      await tester.pumpWidget(
        wrap(
          BayHopSurfaceMotionScope(
            motion: motion,
            child: const BayHopFrostedSurface(
              child: SizedBox(width: 80, height: 40),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), findsOneWidget);

      motion.setCameraMoving(moving: true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byType(BackdropFilter), findsNothing);
      final container = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('frosted-surface-fill')),
      );
      final decoration = container.decoration! as BoxDecoration;
      // The plain fill compensates for the missing blur with extra opacity.
      expect(decoration.color!.a, closeTo(0.88, 0.001));

      motion.setCameraMoving(moving: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));

      expect(find.byType(BackdropFilter), findsOneWidget);
      final restored = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('frosted-surface-fill')),
      );
      final restoredDecoration = restored.decoration! as BoxDecoration;
      expect(restoredDecoration.color!.a, closeTo(0.78, 0.001));
    });

    testWidgets('caps the in-motion fill opacity at 0.97', (tester) async {
      final motion = SurfaceMotionController()..setCameraMoving(moving: true);
      addTearDown(motion.dispose);

      await tester.pumpWidget(
        wrap(
          BayHopSurfaceMotionScope(
            motion: motion,
            child: const BayHopFrostedSurface(
              opacity: 0.92,
              child: SizedBox(width: 80, height: 40),
            ),
          ),
        ),
      );

      final container = tester.widget<AnimatedContainer>(
        find.byKey(const ValueKey('frosted-surface-fill')),
      );
      final decoration = container.decoration! as BoxDecoration;
      expect(decoration.color!.a, closeTo(0.97, 0.001));
    });
  });
}
