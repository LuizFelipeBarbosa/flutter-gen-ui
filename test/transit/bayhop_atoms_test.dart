import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _M = SurfaceMotionController;

void main() {
  List<BoxShadow>? shadows(WidgetTester t) {
    final k = find.byKey(const ValueKey('bayhop-surface-fill'));
    final d = t.widget<DecoratedBox>(k).decoration as ShapeDecoration;
    return d.shadows;
  }

  Future<void> pump(WidgetTester t, [_M? m]) {
    const box = SizedBox(width: 80, height: 40);
    Widget w = const BayHopSurface(child: box);
    if (m != null) w = BayHopSurfaceMotionScope(motion: m, child: w);
    return t.pumpWidget(Directionality(textDirection: .ltr, child: w));
  }

  testWidgets('renders crisp opaque surface without BackdropFilter blur', (
    t,
  ) async {
    await pump(t);
    expect(find.byType(BackdropFilter), findsNothing);
    expect(shadows(t), hasLength(2));

    final m = _M();
    addTearDown(m.dispose);
    await pump(t, m);
    expect(shadows(t), hasLength(2));

    m.setCameraMoving(moving: true);
    await t.pump();
    expect(find.byType(BackdropFilter), findsNothing);
    expect(shadows(t), hasLength(1));

    m.setCameraMoving(moving: false);
    await t.pump();
    expect(shadows(t), hasLength(2));
  });
}
