import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _M = SurfaceMotionController;

void main() {
  double alpha(WidgetTester t) {
    final k = find.byKey(const ValueKey('frosted-surface-fill'));
    final d = t.widget<AnimatedContainer>(k).decoration! as BoxDecoration;
    return d.color!.a;
  }

  Future<void> pump(WidgetTester t, [_M? m, double o = 0.78]) {
    const box = SizedBox(width: 80, height: 40);
    Widget w = BayHopFrostedSurface(opacity: o, child: box);
    if (m != null) w = BayHopSurfaceMotionScope(motion: m, child: w);
    return t.pumpWidget(Directionality(textDirection: .ltr, child: w));
  }

  testWidgets('blurs unless in motion and caps opacity', (t) async {
    await pump(t);
    expect(find.byType(BackdropFilter), findsOneWidget);
    final m = _M();
    addTearDown(m.dispose);
    await pump(t, m);
    expect(find.byType(BackdropFilter), findsOneWidget);
    final steps = [(true, findsNothing, 0.88), (false, findsOneWidget, 0.78)];
    for (final (mv, blur, want) in steps) {
      m.setCameraMoving(moving: mv);
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      expect(find.byType(BackdropFilter), blur);
      expect(alpha(t), closeTo(want, 0.001));
    }
    m.setCameraMoving(moving: true);
    await pump(t, m, 0.92);
    expect(alpha(t), closeTo(0.97, 0.001));
  });
}
