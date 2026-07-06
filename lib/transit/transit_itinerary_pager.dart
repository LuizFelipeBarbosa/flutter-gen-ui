import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/_json.dart' as json_value;
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';

/// A data-backed walk or drive time for a hop with no usable transit route.
class TransitModeOption {
  const TransitModeOption({
    required this.minutes,
    required this.distanceMeters,
    required this.depart,
    required this.arrive,
  });

  static TransitModeOption? fromJson(Object? json) {
    if (json is! Map) return null;
    final value = json_value.map(json);
    final minutes = json_value.integer(value['mins']);
    if (minutes <= 0) return null;
    return TransitModeOption(
      minutes: minutes,
      distanceMeters: json_value.integer(value['distanceMeters']),
      depart: json_value.string(value['depart'], '--:--'),
      arrive: json_value.string(value['arrive'], '--:--'),
    );
  }

  final int minutes;
  final int distanceMeters;
  final String depart;
  final String arrive;
}

/// One stop-to-stop hop of a saved itinerary: real place names plus either a
/// planner-backed journey, walk/drive options when transit doesn't route, or
/// a note explaining why the hop is un-routable.
class TransitItinerarySegment {
  const TransitItinerarySegment({
    required this.from,
    required this.to,
    this.journey,
    this.walkOption,
    this.driveOption,
    this.origin,
    this.destination,
    this.note,
  });

  factory TransitItinerarySegment.fromJson(Map<String, Object?> json) {
    final journeyJson = json['journey'];
    TransitJourney? journey;
    if (journeyJson is Map) {
      journey = TransitJourney.fromJson(json_value.map(journeyJson));
    }
    return TransitItinerarySegment(
      from: json_value.string(json['from'], 'Origin'),
      to: json_value.string(json['to'], 'Destination'),
      journey: (journey?.hasUsableTiming ?? false) ? journey : null,
      walkOption: TransitModeOption.fromJson(json['walk']),
      driveOption: TransitModeOption.fromJson(json['drive']),
      origin: _coordinateFrom(json['fromLat'], json['fromLng']),
      destination: _coordinateFrom(json['toLat'], json['toLng']),
      note: json_value.nullableString(json['note']),
    );
  }

  static LocationCoordinate? _coordinateFrom(Object? lat, Object? lng) {
    final latitude = json_value.nullableDouble(lat);
    final longitude = json_value.nullableDouble(lng);
    if (latitude == null || longitude == null) return null;
    return LocationCoordinate(latitude: latitude, longitude: longitude);
  }

  final String from;
  final String to;
  final TransitJourney? journey;
  final TransitModeOption? walkOption;
  final TransitModeOption? driveOption;
  final LocationCoordinate? origin;
  final LocationCoordinate? destination;
  final String? note;

  /// Whether this hop has a data-backed transit journey to show and select.
  bool get routable => journey != null;

  /// Walk/drive fallback presence is judged by the options themselves, not
  /// the status field — the model occasionally "corrects" unknown enums.
  bool get hasModeOptions => walkOption != null || driveOption != null;

  /// Whether tapping/swiping to this hop can select a route on the map.
  bool get selectable => routable || hasModeOptions;

  TransitModeOption? optionFor(TransitRouteMode mode) {
    return switch (mode) {
      TransitRouteMode.walk => walkOption,
      TransitRouteMode.drive => driveOption,
      TransitRouteMode.transit => null,
    };
  }
}

/// The saved-itinerary trip card: one horizontally swipeable page per hop,
/// with a "Leg N of M" header, page dots, and a shared step-by-step expander
/// for the visible hop. Swiping to a page selects its journey on the map via
/// the enclosing [TransitRouteSelectionScope], the same path as tapping a
/// [TransitJourneyCard].
class TransitItineraryPager extends StatefulWidget {
  const TransitItineraryPager({required this.segments, super.key});

  factory TransitItineraryPager.fromJson(Map<String, Object?> json) {
    return TransitItineraryPager(
      segments: json_value
          .mapList(json['segments'])
          .map(TransitItinerarySegment.fromJson)
          .toList(),
    );
  }

  final List<TransitItinerarySegment> segments;

  @override
  State<TransitItineraryPager> createState() => _TransitItineraryPagerState();
}

class _TransitItineraryPagerState extends State<TransitItineraryPager> {
  static const double _pageHeight = 172;

  late PageController _controller;
  late int _page = _initialPage();
  bool _stepsOpen = false;
  String? _lastAutoSelectedKey;

  /// The walk/drive choice per option page; defaults to walk when present.
  final _modeByPage = <int, TransitRouteMode>{};

  @override
  void initState() {
    super.initState();
    _controller = PageController(initialPage: _page);
    _scheduleInitialSelection();
  }

  @override
  void didUpdateWidget(covariant TransitItineraryPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_segmentsKey(oldWidget.segments) == _segmentsKey(widget.segments)) {
      return;
    }
    _modeByPage.clear();
    _page = _initialPage();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients) return;
      _controller.jumpToPage(_page);
    });
    _scheduleInitialSelection();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  int _initialPage() {
    final segments = widget.segments;
    final recommended = segments.indexWhere(
      (segment) => segment.journey?.recommended ?? false,
    );
    if (recommended >= 0) return recommended;
    final selectable = segments.indexWhere((segment) => segment.selectable);
    return selectable >= 0 ? selectable : 0;
  }

  void _scheduleInitialSelection() {
    final key = _segmentsKey(widget.segments);
    if (_lastAutoSelectedKey == key) return;
    _lastAutoSelectedKey = key;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _selectPage(_page);
    });
  }

  void _selectPage(int index) {
    if (index < 0 || index >= widget.segments.length) return;
    final scope = TransitRouteSelectionScope.maybeOf(context);
    if (scope == null) return;

    final segment = widget.segments[index];
    final journey = segment.journey;
    if (journey != null) {
      scope.selectRoute(
        TransitRouteSelection(
          journey: journey,
          origin: segment.origin,
          destination: segment.destination,
        ),
      );
      return;
    }

    final mode = _modeFor(index, segment);
    final option = mode == null ? null : segment.optionFor(mode);
    if (mode == null || option == null) return;
    scope.selectRoute(
      TransitRouteSelection(
        journey: _syntheticJourney(segment, option),
        mode: mode,
        origin: segment.origin,
        destination: segment.destination,
      ),
    );
  }

  TransitRouteMode? _modeFor(int index, TransitItinerarySegment segment) {
    final chosen = _modeByPage[index];
    if (chosen != null && segment.optionFor(chosen) != null) return chosen;
    if (segment.walkOption != null) return TransitRouteMode.walk;
    if (segment.driveOption != null) return TransitRouteMode.drive;
    return null;
  }

  void _handleModeSelected(int index, TransitRouteMode mode) {
    if (_modeByPage[index] == mode) return;
    setState(() => _modeByPage[index] = mode);
    _selectPage(index);
  }

  /// A minimal journey for a walk/drive option: labels, clocks, and one leg
  /// so the map overlay id is stable. Never rendered as leg chips.
  TransitJourney _syntheticJourney(
    TransitItinerarySegment segment,
    TransitModeOption option,
  ) {
    return TransitJourney(
      from: segment.from,
      to: segment.to,
      depart: option.depart,
      arrive: option.arrive,
      duration: option.minutes,
      changes: 0,
      fare: '',
      crowd: '',
      legs: [
        TransitLeg(
          type: TransitLegType.walk,
          minutes: option.minutes,
          to: segment.to,
        ),
      ],
      recommended: false,
      tag: '',
    );
  }

  void _handlePageChanged(int index) {
    setState(() => _page = index);
    _selectPage(index);
  }

  @override
  Widget build(BuildContext context) {
    final segments = widget.segments;
    if (segments.isEmpty) {
      return const TransitNoteCard(
        tone: TransitNoteTone.warning,
        text:
            'No saved-itinerary segments were supplied, so there is no trip '
            'to page through.',
      );
    }

    final current = segments[_page.clamp(0, segments.length - 1)];
    final journey = current.journey;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const TransitBadgePill(label: 'Saved itinerary'),
              const Spacer(),
              if (segments.length > 1)
                Text(
                  'Leg ${_page + 1} of ${segments.length}',
                  style: BayHopText.mono(color: BayHopColors.ink2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: _pageHeight,
            child: PageView.builder(
              key: const ValueKey('itinerary-pager'),
              controller: _controller,
              onPageChanged: _handlePageChanged,
              itemCount: segments.length,
              itemBuilder: (context, index) {
                final segment = segments[index];
                final Widget page;
                if (segment.routable) {
                  page = _JourneyPage(segment: segment);
                } else if (segment.hasModeOptions) {
                  page = _ModeOptionsPage(
                    segment: segment,
                    index: index,
                    selectedMode:
                        _modeFor(index, segment) ?? TransitRouteMode.walk,
                    onModeSelected: (mode) =>
                        _handleModeSelected(index, mode),
                  );
                } else {
                  page = _NotePage(segment: segment);
                }
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _selectPage(index),
                  child: ClipRect(child: page),
                );
              },
            ),
          ),
          if (segments.length > 1) ...[
            const SizedBox(height: 4),
            _PageDots(
              count: segments.length,
              active: _page,
              onDotTap: (index) => _controller.animateToPage(
                index,
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
              ),
            ),
          ],
          if (journey != null) ...[
            const SizedBox(height: 2),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _stepsOpen = !_stepsOpen),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: TransitStepsToggleHint(open: _stepsOpen),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: _stepsOpen
                  ? TransitJourneySteps(timeline: journey.timeline)
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ],
      ),
    );
  }
}

String _segmentsKey(List<TransitItinerarySegment> segments) {
  return segments
      .map((segment) {
        final journey = segment.journey;
        final journeyKey = journey == null
            ? 'none'
            : transitJourneyStateKey(journey);
        return '${segment.from}>${segment.to}>${segment.note}>$journeyKey>'
            '${_optionKey(segment.walkOption)}>'
            '${_optionKey(segment.driveOption)}>'
            '${_coordinateKey(segment.origin)}>'
            '${_coordinateKey(segment.destination)}';
      })
      .join('||');
}

String _optionKey(TransitModeOption? option) {
  if (option == null) return 'none';
  return '${option.minutes}:${option.depart}:${option.arrive}';
}

String _coordinateKey(LocationCoordinate? coordinate) {
  if (coordinate == null) return 'none';
  return '${coordinate.latitude},${coordinate.longitude}';
}

/// A routable hop: place names + fare, the journey hero, and leg chips.
class _JourneyPage extends StatelessWidget {
  const _JourneyPage({required this.segment});

  final TransitItinerarySegment segment;

  @override
  Widget build(BuildContext context) {
    final journey = segment.journey!;
    final timeline = journey.timeline;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SegmentTitle(segment: segment, trailing: journey.fareLabel),
        const SizedBox(height: 11),
        TransitJourneyHero(journey: journey, arrive: timeline.arrive),
        const SizedBox(height: 13),
        TransitLegChips(legs: journey.legs),
      ],
    );
  }
}

/// A hop with no transit route: the chosen option's duration hero plus
/// walk/drive chips, in the same layout rhythm as [_JourneyPage].
class _ModeOptionsPage extends StatelessWidget {
  const _ModeOptionsPage({
    required this.segment,
    required this.index,
    required this.selectedMode,
    required this.onModeSelected,
  });

  final TransitItinerarySegment segment;
  final int index;
  final TransitRouteMode selectedMode;
  final ValueChanged<TransitRouteMode> onModeSelected;

  @override
  Widget build(BuildContext context) {
    final option =
        segment.optionFor(selectedMode) ??
        segment.walkOption ??
        segment.driveOption!;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SegmentTitle(segment: segment),
        const SizedBox(height: 11),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              '${option.minutes}',
              style: BayHopText.display(
                size: 48,
                height: 0.85,
                letterSpacing: -1.5,
              ),
            ),
            const SizedBox(width: 11),
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'min',
                    style: BayHopText.body(size: 13, weight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${option.depart} → ${option.arrive}',
                    style: BayHopText.mono(),
                  ),
                ],
              ),
            ),
            const Spacer(),
            if (option.distanceMeters > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  formatDistanceMeters(option.distanceMeters.toDouble()),
                  style: BayHopText.body(
                    size: 12.5,
                    weight: FontWeight.w600,
                    color: BayHopColors.ink2,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            if (segment.walkOption case final walk?) ...[
              _ModeChip(
                key: ValueKey('mode-chip-walk-$index'),
                icon: Icons.directions_walk_rounded,
                label: 'Walk · ${walk.minutes} min',
                selected: selectedMode == TransitRouteMode.walk,
                onTap: () => onModeSelected(TransitRouteMode.walk),
              ),
              const SizedBox(width: 8),
            ],
            if (segment.driveOption case final drive?)
              _ModeChip(
                key: ValueKey('mode-chip-drive-$index'),
                icon: Icons.directions_car_rounded,
                label: 'Drive · ${drive.minutes} min',
                selected: selectedMode == TransitRouteMode.drive,
                onTap: () => onModeSelected(TransitRouteMode.drive),
              ),
          ],
        ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : BayHopColors.ink2;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? BayHopColors.ink : BayHopColors.chipBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 6),
            Text(
              label,
              style: BayHopText.body(
                size: 12.5,
                weight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An un-routable hop: place names + a warning body in the note style.
class _NotePage extends StatelessWidget {
  const _NotePage({required this.segment});

  final TransitItinerarySegment segment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SegmentTitle(segment: segment),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: BayHopColors.warn.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: BayHopColors.warn.withValues(alpha: 0.28),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: BayHopColors.warn,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  segment.note ??
                      'No data-backed transit time is available for this leg.',
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: BayHopText.body(
                    weight: FontWeight.w600,
                    color: BayHopColors.warnText,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SegmentTitle extends StatelessWidget {
  const _SegmentTitle({required this.segment, this.trailing = ''});

  final TransitItinerarySegment segment;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            '${segment.from} → ${segment.to}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: BayHopText.body(size: 14.5, weight: FontWeight.w800),
          ),
        ),
        if (trailing.isNotEmpty) ...[
          const SizedBox(width: 8),
          Text(
            trailing,
            style: BayHopText.mono(size: 14, color: BayHopColors.ink),
          ),
        ],
      ],
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({
    required this.count,
    required this.active,
    required this.onDotTap,
  });

  final int count;
  final int active;
  final ValueChanged<int> onDotTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          GestureDetector(
            key: ValueKey('itinerary-dot-$i'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onDotTap(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: i == active ? 18 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == active
                      ? BayHopColors.ink
                      : BayHopColors.faintLine,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
