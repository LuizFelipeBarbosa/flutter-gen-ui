import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// The one draggable sheet of the map-first shell.
///
/// Hosts a single scrollable with a compact header (drag handle + the
/// Transit | Explore toggle) followed by the active mode's content. Replaces
/// the old two-page IndexedStack and its 80dp bottom navigation bar.
class ShellSheet extends StatelessWidget {
  const ShellSheet({
    required this.sheetController,
    required this.mode,
    required this.onModeChanged,
    required this.transitContent,
    required this.exploreContent,
    this.overlayContent,
    super.key,
  });

  /// Snap sizes shared with the shell (send actions animate between them).
  /// The mid detent stays below half height so it doesn't cover the user's
  /// location puck on the map.
  static const double minSize = 0.16;
  static const double midSize = 0.40;
  static const double fullSize = 0.92;

  final DraggableScrollableController sheetController;
  final ValueListenable<BayHopMode> mode;
  final ValueChanged<BayHopMode> onModeChanged;
  final Widget transitContent;
  final Widget exploreContent;

  /// When set (the directions card), it replaces the header + mode content
  /// entirely; the mode state is untouched, so closing the overlay restores
  /// the previous Transit/Explore content as-is.
  final Widget? overlayContent;

  @override
  Widget build(BuildContext context) {
    return ScrollConfiguration(
      behavior: const ShellSheetScrollBehavior(),
      child: DraggableScrollableSheet(
        controller: sheetController,
        initialChildSize: midSize,
        minChildSize: minSize,
        maxChildSize: fullSize,
        snap: true,
        snapSizes: const [minSize, midSize, fullSize],
        builder: (context, scrollController) {
          return PointerInterceptor(
            intercepting: kIsWeb,
            child: _SheetSurface(
              child: SafeArea(
                top: false,
                child: ValueListenableBuilder<BayHopMode>(
                  valueListenable: mode,
                  builder: (context, activeMode, _) {
                    final overlay = overlayContent;
                    // ListView already wraps each child in a RepaintBoundary
                    // (addRepaintBoundaries), so the content needs no extra
                    // paint isolation here.
                    return ListView(
                      key: const ValueKey('transit-sheet-scrollable'),
                      controller: scrollController,
                      padding: EdgeInsets.zero,
                      children: overlay != null
                          ? [const ShellSheetDragHandle(), overlay]
                          : [
                              ShellSheetHeader(
                                mode: activeMode,
                                onModeChanged: onModeChanged,
                              ),
                              if (activeMode == BayHopMode.transit)
                                transitContent
                              else
                                exploreContent,
                            ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The desktop variant: the same header + content in a fixed floating panel
/// instead of a draggable sheet.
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

  /// See [ShellSheet.overlayContent].
  final Widget? overlayContent;

  @override
  Widget build(BuildContext context) {
    return PointerInterceptor(
      intercepting: kIsWeb,
      child: BayHopFrostedSurface(
        opacity: 0.92,
        boxShadow: const [
          BoxShadow(
            color: Color(0x21121C26),
            blurRadius: 40,
            offset: Offset(0, 10),
          ),
        ],
        child: ValueListenableBuilder<BayHopMode>(
          valueListenable: mode,
          builder: (context, activeMode, _) {
            final overlay = overlayContent;
            return ListView(
              key: const ValueKey('transit-sheet-scrollable'),
              padding: EdgeInsets.zero,
              children: overlay != null
                  ? [const SizedBox(height: 12), overlay]
                  : [
                      ShellSheetHeader(
                        mode: activeMode,
                        onModeChanged: onModeChanged,
                        showDragHandle: false,
                      ),
                      if (activeMode == BayHopMode.transit)
                        transitContent
                      else
                        exploreContent,
                    ],
            );
          },
        ),
      ),
    );
  }
}

/// Lets mouse users drag the sheet like a touch surface.
class ShellSheetScrollBehavior extends MaterialScrollBehavior {
  const ShellSheetScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
    ...super.dragDevices,
    PointerDeviceKind.mouse,
  };
}

/// Drag handle plus the compact Transit | Explore segmented toggle.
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
    return Column(
      children: [
        if (showDragHandle)
          const ShellSheetDragHandle()
        else
          const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _ModeToggle(mode: mode, onModeChanged: onModeChanged),
        ),
      ],
    );
  }
}

/// The sheet's grab affordance, shared by the mode header and overlay
/// content (which replaces the header but must stay draggable).
class ShellSheetDragHandle extends StatelessWidget {
  const ShellSheetDragHandle({super.key});

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeUpDown,
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 6),
        child: Center(
          child: Container(
            key: const ValueKey('transit-sheet-drag-handle'),
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFF14181C).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ),
      ),
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode, required this.onModeChanged});

  final BayHopMode mode;
  final ValueChanged<BayHopMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: BayHopColors.chipBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ModeSegment(
              key: const ValueKey('shell-mode-transit'),
              label: 'Transit',
              icon: Icons.train_rounded,
              selected: mode == BayHopMode.transit,
              onTap: () => onModeChanged(BayHopMode.transit),
            ),
            _ModeSegment(
              key: const ValueKey('shell-mode-explore'),
              label: 'Explore',
              icon: Icons.travel_explore_rounded,
              selected: mode == BayHopMode.explore,
              onTap: () => onModeChanged(BayHopMode.explore),
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? BayHopColors.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x1A121C26),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? BayHopColors.ink : BayHopColors.muted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: BayHopText.body(
                  size: 13,
                  weight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? BayHopColors.ink : BayHopColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetSurface extends StatelessWidget {
  const _SheetSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BayHopFrostedSurface(
      key: const ValueKey('transit-bottom-sheet'),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      blur: 26,
      opacity: 0.92,
      boxShadow: const [
        BoxShadow(
          color: Color(0x21121C26),
          blurRadius: 40,
          offset: Offset(0, -8),
        ),
      ],
      child: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(
            top: BorderSide(color: Color(0xD9FFFFFF)),
          ),
        ),
        child: child,
      ),
    );
  }
}
