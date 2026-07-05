import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Opens the itinerary as a modal sheet over the shell.
///
/// A modal keeps the main sheet's mode and scroll position untouched and
/// brings scrim + swipe-to-dismiss for free. On wide screens the sheet stays
/// a centered 560dp column instead of stretching across the display.
Future<void> showItinerarySheet(
  BuildContext context, {
  required ItineraryController controller,
  MapFocusController? mapFocus,
  VoidCallback? onRoute,
  ValueChanged<ItineraryStop>? onDirections,
}) {
  final width = MediaQuery.sizeOf(context).width;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: width > 600 ? const BoxConstraints(maxWidth: 560) : null,
    builder: (sheetContext) {
      return PointerInterceptor(
        intercepting: kIsWeb,
        child: ItinerarySheet(
          controller: controller,
          mapFocus: mapFocus,
          onRoute: onRoute,
          onDirections: onDirections,
        ),
      );
    },
  );
}

/// The itinerary editor: numbered stops (matching the map's purple pins),
/// drag-to-reorder, remove with undo, clear with confirmation, and a
/// "Route this trip" action.
class ItinerarySheet extends StatelessWidget {
  const ItinerarySheet({
    required this.controller,
    this.mapFocus,
    this.onRoute,
    this.onDirections,
    super.key,
  });

  final ItineraryController controller;
  final MapFocusController? mapFocus;
  final VoidCallback? onRoute;

  /// Opens turn-by-turn-style directions to one stop (closes this sheet
  /// first).
  final ValueChanged<ItineraryStop>? onDirections;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: BayHopColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            boxShadow: [
              BoxShadow(
                color: Color(0x2414181C),
                blurRadius: 24,
                offset: Offset(0, -8),
              ),
            ],
          ),
          // The sheet hosts its own messenger so undo snackbars appear inside
          // the modal instead of hidden behind it on the root scaffold.
          child: ScaffoldMessenger(
            child: Scaffold(
              key: const ValueKey('itinerary-sheet'),
              backgroundColor: Colors.transparent,
              body: ValueListenableBuilder<List<ItineraryStop>>(
                valueListenable: controller,
                builder: (context, stops, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _SheetHeader(
                        stops: stops,
                        onClear: () => _confirmClear(context, stops.length),
                      ),
                      Expanded(
                        child: stops.isEmpty
                            ? const _EmptyItinerary()
                            : _StopList(
                                stops: stops,
                                scrollController: scrollController,
                                controller: controller,
                                mapFocus: mapFocus,
                                onDirections: onDirections,
                              ),
                      ),
                      if (stops.isNotEmpty && onRoute != null)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                            child: FilledButton.icon(
                              key: const ValueKey('itinerary-route-trip'),
                              onPressed: () {
                                Navigator.of(context).pop();
                                onRoute!();
                              },
                              icon: const Icon(Icons.alt_route_rounded),
                              label: const Text('Route this trip'),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmClear(BuildContext context, int count) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final label = count == 1 ? '1 saved stop' : '$count saved stops';
        return AlertDialog(
          title: const Text('Clear itinerary?'),
          content: Text('This removes $label.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
    if (confirmed ?? false) controller.clear();
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.stops, required this.onClear});

  final List<ItineraryStop> stops;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final duration = stops.fold<int>(
      0,
      (total, stop) => total + stop.durationMinutes,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Column(
        children: [
          Container(
            width: 40,
            height: 5,
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF14181C).withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Row(
            children: [
              Text('Itinerary', style: BayHopText.display(size: 18)),
              const SizedBox(width: 10),
              if (stops.isNotEmpty) ...[
                _HeaderChip(
                  label: stops.length == 1 ? '1 stop' : '${stops.length} stops',
                ),
                const SizedBox(width: 6),
                _HeaderChip(label: _durationLabel(duration)),
              ],
              const Spacer(),
              if (stops.isNotEmpty)
                TextButton(
                  onPressed: onClear,
                  child: const Text('Clear'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  String _durationLabel(int minutes) {
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (hours == 0) return '$rest min';
    if (rest == 0) return '${hours}h';
    return '${hours}h ${rest}m';
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: BayHopText.body(
          size: 11.5,
          weight: FontWeight.w700,
          color: BayHopColors.ink2,
        ),
      ),
    );
  }
}

class _StopList extends StatelessWidget {
  const _StopList({
    required this.stops,
    required this.scrollController,
    required this.controller,
    required this.mapFocus,
    required this.onDirections,
  });

  final List<ItineraryStop> stops;
  final ScrollController scrollController;
  final ItineraryController controller;
  final MapFocusController? mapFocus;
  final ValueChanged<ItineraryStop>? onDirections;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      scrollController: scrollController,
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
      itemCount: stops.length,
      onReorderItem: controller.reorder,
      itemBuilder: (context, index) {
        final stop = stops[index];
        return _StopTile(
          key: ValueKey('itinerary-stop-${stop.localId}'),
          stop: stop,
          index: index,
          onRemove: () => _removeWithUndo(context, stop),
          onTap: _focusActionFor(context, stop),
          onDirections: _directionsActionFor(context, stop),
        );
      },
    );
  }

  VoidCallback? _focusActionFor(BuildContext context, ItineraryStop stop) {
    final focus = mapFocus;
    final latitude = stop.latitude;
    final longitude = stop.longitude;
    if (focus == null || latitude == null || longitude == null) return null;

    return () {
      Navigator.of(context).pop();
      focus.focus(
        LocationCoordinate(latitude: latitude, longitude: longitude),
      );
    };
  }

  VoidCallback? _directionsActionFor(BuildContext context, ItineraryStop stop) {
    final onDirections = this.onDirections;
    if (onDirections == null) return null;
    if (stop.latitude == null || stop.longitude == null) return null;

    return () {
      Navigator.of(context).pop();
      onDirections(stop);
    };
  }

  void _removeWithUndo(BuildContext context, ItineraryStop stop) {
    final removed = controller.removeStop(stop.localId);
    if (removed == null) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Removed ${removed.$1.title}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => controller.insertStop(removed.$2, removed.$1),
          ),
        ),
      );
  }
}

class _StopTile extends StatelessWidget {
  const _StopTile({
    required this.stop,
    required this.index,
    required this.onRemove,
    required this.onTap,
    required this.onDirections,
    super.key,
  });

  final ItineraryStop stop;
  final int index;
  final VoidCallback onRemove;
  final VoidCallback? onTap;
  final VoidCallback? onDirections;

  @override
  Widget build(BuildContext context) {
    final address = stop.address;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: BayHopColors.bgTop,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: BayHopColors.hairline),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                _StopNumber(number: index + 1, hollow: onTap == null),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stop.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.body(weight: FontWeight.w800),
                      ),
                      if (address != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          address,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BayHopText.body(
                            size: 12,
                            color: BayHopColors.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onDirections != null)
                  IconButton(
                    key: ValueKey('itinerary-directions-${stop.localId}'),
                    tooltip: 'Directions',
                    onPressed: onDirections,
                    icon: const Icon(
                      Icons.directions_rounded,
                      size: 20,
                      color: BayHopColors.aiBlue,
                    ),
                  ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: onRemove,
                  icon: const Icon(Icons.close_rounded, size: 20),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      size: 20,
                      color: BayHopColors.faint,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The numbered disc, drawn to match the map's itinerary pins so the list and
/// the map read as one system.
class _StopNumber extends StatelessWidget {
  const _StopNumber({required this.number, required this.hollow});

  final int number;

  /// Hollow discs mark stops without coordinates (nothing to focus on the
  /// map).
  final bool hollow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: hollow ? Colors.transparent : BayHopColors.aiPurple,
        shape: BoxShape.circle,
        border: Border.all(
          color: hollow ? BayHopColors.faintLine : Colors.white,
          width: 2,
        ),
        boxShadow: hollow
            ? null
            : const [
                BoxShadow(
                  color: Color(0x2E5A4BE0),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
      ),
      child: Text(
        '$number',
        style: BayHopText.mono(
          size: 12.5,
          weight: FontWeight.w800,
          color: hollow ? BayHopColors.muted : Colors.white,
        ),
      ),
    );
  }
}

class _EmptyItinerary extends StatelessWidget {
  const _EmptyItinerary();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Text(
        'Add places from generated result cards in Explore. Saved stops show '
        'as numbered pins on the map and can be routed as one trip.',
        style: BayHopText.body(color: BayHopColors.muted, height: 1.35),
      ),
    );
  }
}
