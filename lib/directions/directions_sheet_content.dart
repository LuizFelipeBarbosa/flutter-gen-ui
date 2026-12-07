import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';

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
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (_, s, _) => s == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const .fromLTRB(16, 4, 16, 20),
            child: _col(
              [
                _header(s.destination),
                if (s.origin == null)
                  _locationPrompt()
                else ...[
                  _modeTabs(s),
                  _selectedBody(s),
                ],
              ],
              12,
              .stretch,
            ),
          ),
  );
  Widget _header(DirectionsPlace d) => Row(
    crossAxisAlignment: .start,
    children: [
      Expanded(
        child: _col([
          _ellip(d.label, BayHopText.display(size: 18), 2),
          if (d.subtitle case final sub? when sub.isNotEmpty)
            _ellip(sub, BayHopText.muted),
          if (onAskAbout != null)
            ActionChip(
              key: const ValueKey('directions-ask-bayhop'),
              avatar: _ic(Icons.auto_awesome_rounded, 14, BayHopColors.ink2),
              label: Text('Ask BayHop', style: BayHopText.ink2),
              backgroundColor: BayHopColors.chipBg,
              side: .none,
              shape: const StadiumBorder(),
              visualDensity: .compact,
              onPressed: () => onAskAbout?.call(d.label),
            ),
        ], 4),
      ),
      IconButton(
        key: const ValueKey('directions-close-button'),
        tooltip: 'Close directions',
        onPressed: onClose,
        icon: _ic(Icons.close_rounded, 20),
      ),
    ],
  );
  Widget _modeTabs(DirectionsState s) => Container(
    padding: const .all(3),
    decoration: _pill(BayHopColors.chipBg),
    child: Row(
      children: [
        for (final m in DirectionsTravelMode.values)
          Expanded(child: _tab(m, s.requests[m], s.selectedMode == m)),
      ],
    ),
  );
  Widget _tab(DirectionsTravelMode m, DirectionsRequestState? req, bool sel) {
    final c = sel ? BayHopColors.ink : BayHopColors.muted;
    final label = switch (req?.status) {
      .loading => const BayHopSkeletonBar(width: 32, height: 11),
      .loaded => Text(
        _dur(req!.route!.durationMinutes, true),
        style: _mono(c, .w700),
      ),
      .error || null => Text('—', style: _mono(c)),
    };
    return Material(
      key: ValueKey('directions-mode-${m.name}'),
      type: .transparency,
      child: InkWell(
        borderRadius: _r999,
        onTap: () => controller.selectMode(m),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const .symmetric(horizontal: 10, vertical: 7),
          decoration: _pill(
            sel ? BayHopColors.surface : Colors.transparent,
            sel ? _shadow : null,
          ),
          child: Row(
            mainAxisAlignment: .center,
            mainAxisSize: .min,
            spacing: 6,
            children: [_ic(_modeIcons[m.index], 16, c), label],
          ),
        ),
      ),
    );
  }

  Widget _selectedBody(DirectionsState s) =>
      switch (s.selectedRequest?.status) {
        .loading || null => _col(const [
          BayHopSkeletonBar(width: 120, height: 22),
          BayHopSkeletonBar(width: 190, height: 13),
        ], 8),
        .error => _col([
          Text(
            s.selectedRequest?.message ?? 'Could not load directions.',
            style: BayHopText.ink2,
          ),
          TextButton(
            key: const ValueKey('directions-retry-button'),
            onPressed: () => controller.retry(s.selectedMode),
            child: const Text('Try again'),
          ),
        ], 4),
        .loaded => _routeBody(s.selectedRequest!.route!),
      };
  Widget _routeBody(DirectionsRoute r) => _col([
    Text(
      _dur(r.durationMinutes, false),
      key: const ValueKey('directions-duration'),
      style: BayHopText.display(size: 24),
    ),
    Text(_facts(r, currentTime), style: BayHopText.muted),
    if (r.mode == .transit && r.steps.isNotEmpty)
      Padding(
        padding: const .only(top: 8),
        child: _col([for (final s in r.steps) _step(s)], 8),
      ),
  ], 4);
  Widget _locationPrompt() => _col([
    Text(
      'Directions start from your current location. Share it to see walk, '
      'drive, and transit routes.',
      style: BayHopText.ink2,
    ),
    if (onRequestLocation case final action?)
      FilledButton.icon(
        key: const ValueKey('directions-enable-location'),
        onPressed: action,
        icon: _ic(Icons.my_location_rounded),
        label: const Text('Use current location'),
      ),
  ], 8);
}

const BorderRadius _r999 = .all(.circular(999));
const _shadow = [
  BoxShadow(color: Color(0x1A121C26), blurRadius: 8, offset: Offset(0, 2)),
];
const List<IconData> _modeIcons = [
  Icons.directions_walk_rounded,
  Icons.directions_car_rounded,
  Icons.train_rounded,
];
String _facts(DirectionsRoute r, DateTime Function()? now) {
  final arr = (now ?? DateTime.now)().add(Duration(minutes: r.durationMinutes));
  final l = arr.isUtc ? arr.toLocal() : arr;
  return [
    'arrive ${l.hour}:${l.minute.toString().padLeft(2, '0')}',
    formatDistanceMeters(r.distanceMeters.toDouble()),
    if (r.fare.isNotEmpty) r.fare,
  ].join(' · ');
}

Widget _step(DirectionsRouteStep s) {
  final l = s.isTransit ? directionsStepLine(s) : null;
  final (from, to) = (s.departureStopName, s.arrivalStopName);
  final lbl = l == null
      ? 'Walk'
      : from != null && to != null
      ? '$from → $to'
      : l.label;
  return Row(
    spacing: 8,
    children: [
      if (l == null)
        _ic(Icons.directions_walk_rounded, 16, BayHopColors.muted)
      else
        BayHopLineBullet(
          label: l.shortLabel.isEmpty ? l.label : l.shortLabel,
          color: l.color,
        ),
      Expanded(child: _ellip(lbl, BayHopText.ink2)),
      Text('${s.durationMinutes} min', style: _mono()),
    ],
  );
}

Widget _col(List<Widget> c, [double s = 0, CrossAxisAlignment a = .start]) =>
    Column(crossAxisAlignment: a, spacing: s, children: c);
Icon _ic(IconData d, [double s = 16, Color? c]) => Icon(d, size: s, color: c);
BoxDecoration _pill(Color c, [List<BoxShadow>? s]) =>
    BoxDecoration(color: c, borderRadius: _r999, boxShadow: s);
TextStyle _mono([Color c = BayHopColors.muted, FontWeight w = .w600]) =>
    BayHopText.mono(size: 11.5, color: c, weight: w);
Text _ellip(String text, TextStyle style, [int maxLines = 1]) =>
    Text(text, maxLines: maxLines, overflow: .ellipsis, style: style);
String _dur(int m, bool short) {
  if (m < 60) return short ? '$m m' : '$m min';
  final (h, r) = (m ~/ 60, m % 60);
  if (short) return r == 0 ? '${h}h' : '${h}h${r.toString().padLeft(2, '0')}';
  return r == 0 ? '$h hr' : '$h hr $r min';
}
