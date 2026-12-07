import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:figma_squircle/figma_squircle.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

typedef _C = BayHopColors;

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

  Widget _panelSurface(Widget c, {bool bottomSheet = false, Key? key}) {
    final radius = bottomSheet
        ? const SmoothBorderRadius.vertical(
            top: SmoothRadius(cornerRadius: 24, cornerSmoothing: 0.6),
          )
        : bayHopSmoothRadius(20);
    final shadows = bottomSheet
        ? const [
            BoxShadow(
              color: Color(0x1F161513),
              blurRadius: 22,
              offset: Offset(0, -4),
            ),
          ]
        : const [
            BoxShadow(
              color: Color(0x16161513),
              blurRadius: 18,
              offset: Offset(0, 6),
            ),
          ];
    return PointerInterceptor(
      intercepting: kIsWeb,
      child: BayHopSurface(
        key: key,
        color: _C.bgTop,
        borderRadius: radius,
        boxShadow: shadows,
        child: c,
      ),
    );
  }

  Widget _body([ScrollController? sc]) => _ShellPanelBody(
    mode: mode,
    onModeChanged: onModeChanged,
    transitContent: transitContent,
    exploreContent: exploreContent,
    overlayContent: overlayContent,
    scrollController: sc,
  );

  @override
  Widget build(BuildContext context) => _panelSurface(_body());
}

class _ShellPanelBody extends StatefulWidget {
  const _ShellPanelBody({
    required this.mode,
    required this.onModeChanged,
    required this.transitContent,
    required this.exploreContent,
    this.overlayContent,
    this.scrollController,
  });
  final ValueListenable<BayHopMode> mode;
  final ValueChanged<BayHopMode> onModeChanged;
  final Widget transitContent;
  final Widget exploreContent;
  final Widget? overlayContent;
  final ScrollController? scrollController;

  @override
  State<_ShellPanelBody> createState() => _ShellPanelBodyState();
}

class _ShellPanelBodyState extends State<_ShellPanelBody> {
  ScrollController? _ownedController;
  late String _activeKey;

  ScrollController get _effectiveController =>
      widget.scrollController ?? (_ownedController ??= ScrollController());

  String _computeKey() =>
      widget.overlayContent != null ? 'overlay' : widget.mode.value.name;

  @override
  void initState() {
    super.initState();
    _activeKey = _computeKey();
    widget.mode.addListener(_onSwitch);
  }

  @override
  void didUpdateWidget(covariant _ShellPanelBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mode != widget.mode) {
      oldWidget.mode.removeListener(_onSwitch);
      widget.mode.addListener(_onSwitch);
    }
    _onSwitch();
  }

  @override
  void dispose() {
    widget.mode.removeListener(_onSwitch);
    _ownedController?.dispose();
    super.dispose();
  }

  void _onSwitch() {
    final next = _computeKey();
    if (next == _activeKey) return;
    _activeKey = next;
    final sc = _effectiveController;
    if (sc.hasClients && sc.offset > 0) sc.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: widget.mode,
    builder: (_, a, _) {
      final hasHandle = widget.scrollController != null;
      final ov = widget.overlayContent;
      final content =
          ov ?? (a == .transit ? widget.transitContent : widget.exploreContent);
      final headerExtent = ov != null
          ? (hasHandle ? 24.0 : 10.0)
          : (hasHandle ? 70.0 : 58.0);
      final headerWidget = ov != null
          ? (hasHandle
                ? const ShellSheetDragHandle()
                : const SizedBox(height: 10))
          : ShellSheetHeader(
              mode: a,
              onModeChanged: widget.onModeChanged,
              showDragHandle: hasHandle,
            );
      return CustomScrollView(
        key: const ValueKey('transit-sheet-scrollable'),
        controller: _effectiveController,
        slivers: [
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyHeaderDelegate(
              extent: headerExtent,
              child: ColoredBox(color: _C.bgTop, child: headerWidget),
            ),
          ),
          SliverToBoxAdapter(
            child:
                ov ??
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeOutCubic,
                  child: KeyedSubtree(
                    key: ValueKey(a.name),
                    child: content,
                  ),
                ),
          ),
        ],
      );
    },
  );
}

class _StickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _StickyHeaderDelegate({required this.extent, required this.child});
  final double extent;
  final Widget child;
  @override
  double get minExtent => extent;
  @override
  double get maxExtent => extent;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      color: _C.bgTop,
      border: overlapsContent
          ? const Border(bottom: BorderSide(color: _C.hairline))
          : null,
    ),
    child: child,
  );
  @override
  bool shouldRebuild(_StickyHeaderDelegate old) =>
      old.extent != extent || old.child != child;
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
  static const double fullSize = 0.86;
  final DraggableScrollableController sheetController;

  Widget _buildSheet(BuildContext _, ScrollController sc) {
    final safe = SafeArea(top: false, child: _body(sc));
    const k = ValueKey('transit-bottom-sheet');
    return _panelSurface(safe, bottomSheet: true, key: k);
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
    final a = _seg(
      'transit',
      'Transit',
      PhosphorIconsRegular.train,
      PhosphorIconsFill.train,
      .transit,
    );
    final b = _seg(
      'explore',
      'Explore',
      PhosphorIconsRegular.compass,
      PhosphorIconsFill.compass,
      .explore,
    );
    final track = Container(
      padding: const EdgeInsets.all(3),
      decoration: bayHopSquircleDecoration(
        color: _C.chipBg,
        radius: 12,
        borderColor: _C.hairline,
      ),
      child: Row(mainAxisSize: .min, children: [a, b]),
    );
    return Column(
      mainAxisAlignment: .center,
      children: [
        if (showDragHandle)
          const ShellSheetDragHandle()
        else
          const SizedBox(height: 8),
        Center(child: track),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _seg(
    String id,
    String label,
    IconData idleIcon,
    IconData activeIcon,
    BayHopMode target,
  ) {
    final sel = mode == target;
    final fg = sel ? _C.ink : _C.muted;
    final dec = sel
        ? bayHopSquircleDecoration(
            color: _C.surface,
            radius: 9,
            borderColor: _C.hairline,
            shadows: const [
              BoxShadow(
                color: Color(0x10161513),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          )
        : const BoxDecoration(color: Colors.transparent);
    final pill = AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: dec,
      child: Row(
        mainAxisSize: .min,
        spacing: 6,
        children: [
          exIc(sel ? activeIcon : idleIcon, 15, sel ? _C.accent : fg),
          Text(label, style: exSt(13, fg, sel ? .w700 : .w600)),
        ],
      ),
    );
    return KeyedSubtree(
      key: ValueKey('shell-mode-$id'),
      child: exTap(pill, () => onModeChanged(target), 9),
    );
  }
}

class ShellSheetDragHandle extends StatelessWidget {
  const ShellSheetDragHandle({super.key});
  @override
  Widget build(BuildContext context) {
    const k = ValueKey('transit-sheet-drag-handle');
    const dec = BoxDecoration(
      color: _C.faintLine,
      borderRadius: BorderRadius.all(Radius.circular(999)),
    );
    const box = DecoratedBox(key: k, decoration: dec);
    const c = Center(child: SizedBox(width: 36, height: 4, child: box));
    final pad = exPadE(const .only(top: 8, bottom: 6), c);
    return MouseRegion(cursor: SystemMouseCursors.resizeUpDown, child: pad);
  }
}
