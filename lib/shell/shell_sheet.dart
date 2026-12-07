import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

typedef _C = BayHopColors;
const _p = BorderRadius.all(.circular(999));
const _topBd = BoxDecoration(
  border: Border(top: BorderSide(color: Color(0xD9FFFFFF))),
);
BoxShadow _sh(int c, double b, double y) =>
    .new(color: Color(c), blurRadius: b, offset: Offset(0, y));
Widget _top({required bool handle}) =>
    handle ? const ShellSheetDragHandle() : const SizedBox(height: 12);

class ShellPanel extends StatelessWidget {
  const ShellPanel({
    required this.mode,
    required this.onModeChanged,
    required this.transitContent,
    required this.exploreContent,
    this.overlayContent,
    super.key,
  });
  final ValueListenable<BayHopMode> mode;
  final ValueChanged<BayHopMode> onModeChanged;
  final Widget transitContent;
  final Widget exploreContent;
  final Widget? overlayContent;
  Widget toSheet(DraggableScrollableController c) => ShellSheet(
    sheetController: c,
    mode: mode,
    onModeChanged: onModeChanged,
    transitContent: transitContent,
    exploreContent: exploreContent,
    overlayContent: overlayContent,
  );
  Widget _frosted(Widget c, double dy, [Key? k]) => PointerInterceptor(
    intercepting: kIsWeb,
    child: BayHopFrostedSurface(
      key: k,
      borderRadius: k == null
          ? const .all(.circular(24))
          : const .vertical(top: .circular(30)),
      blur: k == null ? 22 : 26,
      opacity: 0.92,
      boxShadow: [_sh(0x21121C26, 40, dy)],
      child: c,
    ),
  );
  Widget _body([ScrollController? sc]) => ValueListenableBuilder(
    valueListenable: mode,
    builder: (_, a, _) {
      final h = sc != null;
      final hdr = ShellSheetHeader(
        mode: a,
        onModeChanged: onModeChanged,
        showDragHandle: h,
      );
      final body = a == .transit ? transitContent : exploreContent;
      final ov = overlayContent;
      final ch = ov != null ? [_top(handle: h), ov] : [hdr, body];
      const k = ValueKey('transit-sheet-scrollable');
      return ListView(key: k, controller: sc, padding: .zero, children: ch);
    },
  );
  @override
  Widget build(BuildContext context) => _frosted(_body(), 10);
}

class ShellSheet extends ShellPanel {
  const ShellSheet({
    required this.sheetController,
    required super.mode,
    required super.onModeChanged,
    required super.transitContent,
    required super.exploreContent,
    super.overlayContent,
    super.key,
  });
  static const double minSize = 0.16;
  static const double midSize = 0.40;
  static const double fullSize = 0.92;
  final DraggableScrollableController sheetController;
  Widget _buildSheet(BuildContext _, ScrollController sc) {
    final safe = SafeArea(top: false, child: _body(sc));
    const k = ValueKey('transit-bottom-sheet');
    return _frosted(DecoratedBox(decoration: _topBd, child: safe), -8, k);
  }

  @override
  Widget build(BuildContext context) => ScrollConfiguration(
    behavior: const ShellSheetScrollBehavior(),
    child: DraggableScrollableSheet(
      controller: sheetController,
      initialChildSize: midSize,
      minChildSize: minSize,
      maxChildSize: fullSize,
      snap: true,
      snapSizes: const [minSize, midSize, fullSize],
      builder: _buildSheet,
    ),
  );
}

class ShellSheetScrollBehavior extends MaterialScrollBehavior {
  const ShellSheetScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, .mouse};
}

class ShellSheetHeader extends StatelessWidget {
  const ShellSheetHeader({
    required this.mode,
    required this.onModeChanged,
    this.showDragHandle = true,
    super.key,
  });
  final BayHopMode mode;
  final ValueChanged<BayHopMode> onModeChanged;
  final bool showDragHandle;
  @override
  Widget build(BuildContext context) {
    const ex = Icons.travel_explore_rounded;
    final a = _seg('transit', 'Transit', Icons.train_rounded, .transit);
    final b = _seg('explore', 'Explore', ex, .explore);
    final row = Row(mainAxisSize: .min, children: [a, b]);
    final pill = exBox(row, _C.chipBg, 999, p: const .all(3));
    final bar = exPadE(const .only(bottom: 4), Center(child: pill));
    final t = _top(handle: showDragHandle);
    return Column(children: [t, bar]);
  }

  Widget _seg(String id, String label, IconData icon, BayHopMode target) {
    final sel = mode == target;
    final fg = sel ? _C.ink : _C.muted;
    final bg = sel ? _C.surface : Colors.transparent;
    final st = exSt(13, fg, sel ? .w700 : .w600);
    final sh = sel ? [_sh(0x1A121C26, 8, 2)] : null;
    final dec = BoxDecoration(color: bg, borderRadius: _p, boxShadow: sh);
    final ch = [exIc(icon, 16, fg), Text(label, style: st)];
    final pill = AnimatedContainer(
      duration: const .new(milliseconds: 180),
      curve: Curves.easeOutCubic,
      padding: exHv(14, 7),
      decoration: dec,
      child: Row(mainAxisSize: .min, spacing: 6, children: ch),
    );
    final tap = exTap(pill, () => onModeChanged(target), 999);
    return KeyedSubtree(key: ValueKey('shell-mode-$id'), child: tap);
  }
}

class ShellSheetDragHandle extends StatelessWidget {
  const ShellSheetDragHandle({super.key});
  @override
  Widget build(BuildContext context) {
    const k = ValueKey('transit-sheet-drag-handle');
    const dec = BoxDecoration(color: Color(0x2E14181C), borderRadius: _p);
    const box = DecoratedBox(key: k, decoration: dec);
    const c = Center(child: SizedBox(width: 40, height: 5, child: box));
    final pad = exPadE(const .only(top: 8, bottom: 6), c);
    return MouseRegion(cursor: SystemMouseCursors.resizeUpDown, child: pad);
  }
}
