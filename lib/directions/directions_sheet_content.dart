import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

/// The tap-a-place directions card hosted by the shell sheet: destination
/// header, Walk | Drive | Transit tabs with per-mode durations, and the
/// selected mode's summary (duration, ETA, distance, transit fare + legs).
class DirectionsSheetContent extends StatelessWidget {
  const DirectionsSheetContent({
    required this.controller,
    required this.onClose,
    this.onAskAbout,
    this.onRequestLocation,
    this.currentTime,
    super.key,
  });

  final DirectionsController controller;
  final VoidCallback onClose;
  final ValueChanged<String>? onAskAbout;
  final Future<void> Function()? onRequestLocation;
  final DateTime Function()? currentTime;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DirectionsState?>(
      valueListenable: controller,
      builder: (context, state, _) {
        if (state == null) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                destination: state.destination,
                onClose: onClose,
                onAskAbout: onAskAbout,
              ),
              const SizedBox(height: 12),
              if (state.origin == null)
                _EnableLocationPrompt(onRequestLocation: onRequestLocation)
              else ...[
                _ModeTabs(state: state, onSelect: controller.selectMode),
                const SizedBox(height: 14),
                _SelectedModeBody(
                  state: state,
                  onRetry: () => controller.retry(state.selectedMode),
                  now: currentTime ?? DateTime.now,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.destination,
    required this.onClose,
    this.onAskAbout,
  });

  final DirectionsPlace destination;
  final VoidCallback onClose;
  final ValueChanged<String>? onAskAbout;

  @override
  Widget build(BuildContext context) {
    final subtitle = destination.subtitle;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                destination.label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: BayHopText.display(size: 18),
              ),
              if (subtitle != null && subtitle.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: BayHopText.body(size: 12, color: BayHopColors.muted),
                ),
              ],
              if (onAskAbout != null) ...[
                const SizedBox(height: 8),
                _AskBayHopChip(
                  onTap: () => onAskAbout?.call(destination.label),
                ),
              ],
            ],
          ),
        ),
        IconButton(
          key: const ValueKey('directions-close-button'),
          tooltip: 'Close directions',
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
      ],
    );
  }
}

class _AskBayHopChip extends StatelessWidget {
  const _AskBayHopChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Material(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          key: const ValueKey('directions-ask-bayhop'),
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 14,
                  color: BayHopColors.ink2,
                ),
                const SizedBox(width: 6),
                Text(
                  'Ask BayHop',
                  style: BayHopText.body(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: BayHopColors.ink2,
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

class _ModeTabs extends StatelessWidget {
  const _ModeTabs({required this.state, required this.onSelect});

  final DirectionsState state;
  final ValueChanged<DirectionsTravelMode> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          for (final mode in DirectionsTravelMode.values)
            Expanded(
              child: _ModeTab(
                key: ValueKey('directions-mode-${mode.name}'),
                mode: mode,
                request: state.requests[mode],
                selected: state.selectedMode == mode,
                onTap: () => onSelect(mode),
              ),
            ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.mode,
    required this.request,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final DirectionsTravelMode mode;
  final DirectionsRequestState? request;
  final bool selected;
  final VoidCallback onTap;

  static IconData _iconFor(DirectionsTravelMode mode) => switch (mode) {
    DirectionsTravelMode.walk => Icons.directions_walk_rounded,
    DirectionsTravelMode.drive => Icons.directions_car_rounded,
    DirectionsTravelMode.transit => Icons.train_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final color = selected ? BayHopColors.ink : BayHopColors.muted;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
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
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_iconFor(mode), size: 16, color: color),
              const SizedBox(width: 6),
              _durationChip(color),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationChip(Color color) {
    return switch (request?.status) {
      DirectionsRequestStatus.loading => const BayHopSkeletonBar(
        width: 32,
        height: 11,
      ),
      DirectionsRequestStatus.loaded => Text(
        _shortDuration(request!.route!.durationMinutes),
        style: BayHopText.mono(
          size: 11.5,
          weight: FontWeight.w700,
          color: color,
        ),
      ),
      DirectionsRequestStatus.error || null => Text(
        '—',
        style: BayHopText.mono(size: 11.5, color: color),
      ),
    };
  }
}

class _SelectedModeBody extends StatelessWidget {
  const _SelectedModeBody({
    required this.state,
    required this.onRetry,
    required this.now,
  });

  final DirectionsState state;
  final VoidCallback onRetry;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final request = state.selectedRequest;

    return switch (request?.status) {
      DirectionsRequestStatus.loading || null => const _LoadingBody(),
      DirectionsRequestStatus.error => _ErrorBody(
        message: request?.message ?? 'Could not load directions.',
        onRetry: onRetry,
      ),
      DirectionsRequestStatus.loaded => _RouteBody(
        route: request!.route!,
        now: now,
      ),
    };
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BayHopSkeletonBar(width: 120, height: 22),
        SizedBox(height: 8),
        BayHopSkeletonBar(width: 190, height: 13),
      ],
    );
  }
}

class _ErrorBody extends StatelessWidget {
  const _ErrorBody({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: BayHopText.body(size: 13, color: BayHopColors.ink2),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: const ValueKey('directions-retry-button'),
            onPressed: onRetry,
            child: const Text('Try again'),
          ),
        ),
      ],
    );
  }
}

class _RouteBody extends StatelessWidget {
  const _RouteBody({required this.route, required this.now});

  final DirectionsRoute route;
  final DateTime Function() now;

  @override
  Widget build(BuildContext context) {
    final arrival = now().add(Duration(minutes: route.durationMinutes));
    final facts = [
      'arrive ${_clock(arrival)}',
      formatDistanceMeters(route.distanceMeters.toDouble()),
      if (route.fare.isNotEmpty) route.fare,
    ].join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _longDuration(route.durationMinutes),
          key: const ValueKey('directions-duration'),
          style: BayHopText.display(size: 24),
        ),
        const SizedBox(height: 3),
        Text(
          facts,
          style: BayHopText.body(size: 13, color: BayHopColors.muted),
        ),
        if (route.mode == DirectionsTravelMode.transit &&
            route.steps.isNotEmpty) ...[
          const SizedBox(height: 12),
          for (final step in route.steps) _StepRow(step: step),
        ],
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step});

  final DirectionsRouteStep step;

  @override
  Widget build(BuildContext context) {
    final minutes = '${step.durationMinutes} min';

    if (!step.isTransit) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            const Icon(
              Icons.directions_walk_rounded,
              size: 16,
              color: BayHopColors.muted,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Walk',
                style: BayHopText.body(size: 13, color: BayHopColors.ink2),
              ),
            ),
            Text(minutes, style: BayHopText.mono(size: 11.5)),
          ],
        ),
      );
    }

    final line = directionsStepLine(step);
    final from = step.departureStopName;
    final to = step.arrivalStopName;
    final rideLabel = from != null && to != null ? '$from → $to' : line.label;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          BayHopLineBullet(
            label: line.shortLabel.isEmpty ? line.label : line.shortLabel,
            color: line.color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              rideLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BayHopText.body(size: 13, color: BayHopColors.ink2),
            ),
          ),
          Text(minutes, style: BayHopText.mono(size: 11.5)),
        ],
      ),
    );
  }
}

class _EnableLocationPrompt extends StatelessWidget {
  const _EnableLocationPrompt({this.onRequestLocation});

  final Future<void> Function()? onRequestLocation;

  @override
  Widget build(BuildContext context) {
    final action = onRequestLocation;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Directions start from your current location. Share it to see '
          'walk, drive, and transit routes.',
          style: BayHopText.body(
            size: 13,
            color: BayHopColors.ink2,
            height: 1.35,
          ),
        ),
        if (action != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('directions-enable-location'),
              onPressed: action,
              icon: const Icon(Icons.my_location_rounded, size: 16),
              label: const Text('Use current location'),
            ),
          ),
        ],
      ],
    );
  }
}

String _shortDuration(int minutes) {
  if (minutes < 60) return '$minutes m';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  if (rest == 0) return '${hours}h';
  return '${hours}h${rest.toString().padLeft(2, '0')}';
}

String _longDuration(int minutes) {
  if (minutes < 60) return '$minutes min';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours hr' : '$hours hr $rest min';
}

String _clock(DateTime value) {
  final local = value.isUtc ? value.toLocal() : value;
  return '${local.hour}:${local.minute.toString().padLeft(2, '0')}';
}
