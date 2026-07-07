import 'package:bayhop/shell/surface_motion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SurfaceMotionController', () {
    test('starts settled', () {
      final controller = SurfaceMotionController();
      addTearDown(controller.dispose);

      expect(controller.value, isFalse);
    });

    testWidgets('sheet motion sets the flag and settles after the delay', (
      tester,
    ) async {
      final controller = SurfaceMotionController()..bumpSheetMotion();
      addTearDown(controller.dispose);

      expect(controller.value, isTrue);

      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value, isTrue, reason: 'still within settle delay');

      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value, isFalse, reason: 'settle timer fired');
    });

    testWidgets('repeated bumps re-arm the settle timer', (tester) async {
      final controller = SurfaceMotionController()..bumpSheetMotion();
      addTearDown(controller.dispose);

      await tester.pump(const Duration(milliseconds: 100));
      controller.bumpSheetMotion();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        controller.value,
        isTrue,
        reason: 'second bump restarted the delay',
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value, isFalse);
    });

    testWidgets('camera motion is level-triggered and combines with sheet '
        'motion', (tester) async {
      final controller = SurfaceMotionController()
        ..setCameraMoving(moving: true);
      addTearDown(controller.dispose);

      expect(controller.value, isTrue);

      // Sheet settling does not clear camera motion.
      controller.bumpSheetMotion();
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.value, isTrue, reason: 'camera still moving');

      controller.setCameraMoving(moving: false);
      expect(controller.value, isFalse);
    });

    testWidgets('dispose cancels a pending settle timer', (tester) async {
      // The widget-test zone fails the test if dispose leaves the settle
      // timer pending.
      SurfaceMotionController()
        ..bumpSheetMotion()
        ..dispose();
    });
  });
}
