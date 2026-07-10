import 'package:bayhop/explore/explore_widgets.dart' as explore_widgets;
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

export 'package:bayhop/transit/live_departures_board.dart';
export 'package:bayhop/transit/transit_models.dart';

/// How a selected route should be drawn and fetched on the map.
enum TransitRouteMode { transit, walk, drive }

/// A route selection published to the map: the journey (labels, legs, and the
/// overlay-id basis), the travel mode to draw it in, and exact endpoint
/// coordinates when the selection source knows them (saved-itinerary hops) —
/// coordinates make the map work outside the Bay Area stop tables.
class TransitRouteSelection {
  const TransitRouteSelection({
    required this.journey,
    this.mode = TransitRouteMode.transit,
    this.origin,
    this.destination,
  });

  final TransitJourney journey;
  final TransitRouteMode mode;
  final LocationCoordinate? origin;
  final LocationCoordinate? destination;
}

class TransitRouteSelectionScope extends InheritedWidget {
  const TransitRouteSelectionScope({
    required this.onRouteSelected,
    required super.child,
    super.key,
  });

  final ValueChanged<TransitRouteSelection> onRouteSelected;

  static TransitRouteSelectionScope? maybeOf(BuildContext context) {
    return context.getInheritedWidgetOfExactType<TransitRouteSelectionScope>();
  }

  void selectJourney(TransitJourney journey) =>
      onRouteSelected(TransitRouteSelection(journey: journey));

  void selectRoute(TransitRouteSelection selection) =>
      onRouteSelected(selection);

  @override
  bool updateShouldNotify(TransitRouteSelectionScope oldWidget) {
    return oldWidget.onRouteSelected != onRouteSelected;
  }
}

class TransitExploreBranch extends StatelessWidget {
  const TransitExploreBranch({
    required this.title,
    required this.query,
    required this.onAction,
    this.subtitle = '',
    this.badge,
    this.destination,
    this.actionName = 'open_explore',
    super.key,
  });

  factory TransitExploreBranch.fromContext(CatalogItemContext context) {
    final json = json_value.map(context.data);
    return TransitExploreBranch(
      title: json_value.string(json['title'], 'Explore nearby'),
      subtitle: json_value.string(json['subtitle']),
      badge: json_value.nullableString(json['badge']),
      destination: json_value.nullableString(json['destination']),
      query: json_value.string(json['query']),
      actionName: json_value.string(json['actionName'], 'open_explore'),
      onAction: (name, actionContext) {
        context.dispatchEvent(
          UserActionEvent(
            name: name,
            sourceComponentId: context.id,
            context: actionContext,
          ),
        );
      },
    );
  }

  final String title;
  final String subtitle;
  final String? badge;
  final String? destination;
  final String query;
  final String actionName;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    final actionContext = <String, Object?>{
      'title': title,
      'query': query,
      'destination': destination,
    }..removeWhere((_, value) => value == null);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => onAction(actionName, actionContext),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: bayHopCardDecoration(radius: 18),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: BayHopColors.aiBlue.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.travel_explore_rounded,
                  color: BayHopColors.aiBlue,
                  size: 21,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BayHopText.body(
                              size: 14.5,
                              weight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          BayHopChip(label: badge!),
                        ],
                      ],
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.body(
                          size: 12.5,
                          color: BayHopColors.muted,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: BayHopColors.faint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A model-authored transit follow-up offered by [SuggestedFollowUps].
class SuggestedFollowUp {
  const SuggestedFollowUp({required this.label, required this.query});

  factory SuggestedFollowUp.fromJson(JsonMap json) {
    return SuggestedFollowUp(
      label: json_value.string(json['label']),
      query: json_value.string(json['query']),
    );
  }

  final String label;
  final String query;
}

/// A horizontal strip of follow-up queries that start fresh user turns.
class SuggestedFollowUps extends StatelessWidget {
  const SuggestedFollowUps({
    required this.suggestions,
    required this.onAction,
    super.key,
  });

  factory SuggestedFollowUps.fromContext(CatalogItemContext context) {
    final json = json_value.map(context.data);
    return SuggestedFollowUps(
      suggestions: [
        for (final item in json_value.mapList(json['suggestions']))
          SuggestedFollowUp.fromJson(item),
      ].take(4).toList(growable: false),
      onAction: (name, actionContext) {
        context.dispatchEvent(
          UserActionEvent(
            name: name,
            sourceComponentId: context.id,
            context: actionContext,
          ),
        );
      },
    );
  }

  final List<SuggestedFollowUp> suggestions;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();

    return explore_widgets.BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: suggestions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final suggestion = suggestions[index];
            return ActionChip(
              avatar: const Icon(Icons.forum_outlined, size: 15),
              label: Text(suggestion.label),
              labelStyle: BayHopText.body(
                size: 12.5,
                weight: FontWeight.w600,
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => onAction('follow_up', {
                'query': suggestion.query,
                'label': suggestion.label,
              }),
            );
          },
        ),
      ),
    );
  }
}

abstract final class TransitPlaceSearch {
  static Widget fromContext(CatalogItemContext context) {
    return explore_widgets.ExplorePlaceSearch.fromContext(context);
  }
}

/// A single trip option, rendered as BayHop's featured-route card: a hero
/// duration, a [TransitLegChips] row, and an expandable step-by-step timeline.
class TransitJourneyCard extends StatefulWidget {
  const TransitJourneyCard({required this.journey, super.key});

  factory TransitJourneyCard.fromJson(Map<String, Object?> json) {
    return TransitJourneyCard(journey: TransitJourney.fromJson(json));
  }

  final TransitJourney journey;

  @override
  State<TransitJourneyCard> createState() => _TransitJourneyCardState();
}

class _TransitJourneyCardState extends State<TransitJourneyCard> {
  late bool _isOpen = widget.journey.recommended;
  String? _lastAutoSelectedJourneyKey;

  @override
  void initState() {
    super.initState();
    _scheduleRecommendedRouteSelection();
  }

  @override
  void didUpdateWidget(covariant TransitJourneyCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (transitJourneyStateKey(oldWidget.journey) !=
        transitJourneyStateKey(widget.journey)) {
      _isOpen = widget.journey.recommended;
      _scheduleRecommendedRouteSelection();
    }
  }

  void _scheduleRecommendedRouteSelection() {
    if (!widget.journey.recommended) return;
    if (!widget.journey.hasUsableTiming) return;

    final key = transitJourneyStateKey(widget.journey);
    if (_lastAutoSelectedJourneyKey == key) return;
    _lastAutoSelectedJourneyKey = key;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      TransitRouteSelectionScope.maybeOf(context)?.selectJourney(
        widget.journey,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final journey = widget.journey;
    if (!journey.hasUsableTiming) {
      return const TransitNoteCard(
        tone: TransitNoteTone.warning,
        text:
            'Transit timing is unavailable for this route. Check route '
            'planner setup or choose stops with mapped coordinates.',
      );
    }

    final timeline = journey.timeline;
    final badge = journey.recommended
        ? 'Recommended'
        : (journey.tag.isNotEmpty ? journey.tag : 'Route');
    final watchController = JourneyWatchScope.maybeOf(context);
    final watchTarget = watchController == null
        ? null
        : resolveJourneyWatchTarget(
            journey,
            now: () => watchController.currentTime,
          );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () {
          TransitRouteSelectionScope.maybeOf(context)?.selectJourney(journey);
          setState(() => _isOpen = !_isOpen);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
          decoration: bayHopCardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TransitBadgePill(
                    label: badge,
                    recommended: journey.recommended,
                  ),
                  const Spacer(),
                  if (journey.fareLabel.isNotEmpty)
                    Text(
                      journey.fareLabel,
                      style: BayHopText.mono(
                        size: 14,
                        color: BayHopColors.ink,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 11),
              TransitJourneyHero(journey: journey, arrive: timeline.arrive),
              const SizedBox(height: 14),
              TransitLegChips(legs: journey.legs),
              if (watchController != null && watchTarget != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: _JourneyWatchToggle(
                    controller: watchController,
                    target: watchTarget,
                  ),
                ),
              ],
              if (!_isOpen)
                const Padding(
                  padding: EdgeInsets.only(top: 13),
                  child: TransitStepsToggleHint(open: false),
                ),
              if (_isOpen) ...[
                const SizedBox(height: 15),
                TransitJourneySteps(timeline: timeline),
                const SizedBox(height: 2),
                const TransitStepsToggleHint(open: true),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _JourneyWatchToggle extends StatelessWidget {
  const _JourneyWatchToggle({
    required this.controller,
    required this.target,
  });

  final JourneyWatchController controller;
  final JourneyWatchTarget target;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final watching = controller.activeTarget == target;
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () async {
              if (watching) {
                controller.stopWatching();
                return;
              }

              final started = await controller.startWatching(target);
              if (!started && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Can't watch this trip live")),
                );
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    watching
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_none_outlined,
                    size: 16,
                    color: BayHopColors.muted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    watching ? 'Watching' : 'Watch',
                    style: BayHopText.body(
                      size: 12.5,
                      weight: FontWeight.w600,
                      color: BayHopColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The card's headline row: the big minute count, depart/arrive clocks, and
/// the change/crowding facts. Shared by [TransitJourneyCard] and the
/// saved-itinerary pager.
class TransitJourneyHero extends StatelessWidget {
  const TransitJourneyHero({
    required this.journey,
    required this.arrive,
    super.key,
  });

  final TransitJourney journey;
  final String arrive;

  @override
  Widget build(BuildContext context) {
    final changesText = journey.changes == 0
        ? 'Direct'
        : journey.changes == 1
        ? '1 change'
        : '${journey.changes} changes';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          '${journey.duration}',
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
                '${journey.depart} → $arrive',
                style: BayHopText.mono(),
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                changesText,
                style: BayHopText.body(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: BayHopColors.ink2,
                ),
              ),
              if (journey.crowd.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  journey.crowd,
                  style: BayHopText.body(size: 11, color: BayHopColors.faint),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The dark card badge ("Recommended", a tag, or the pager's "Saved
/// itinerary" label), with a star when [recommended].
class TransitBadgePill extends StatelessWidget {
  const TransitBadgePill({
    required this.label,
    this.recommended = false,
    super.key,
  });

  final String label;
  final bool recommended;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: BayHopColors.ink,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (recommended) ...[
            const Icon(Icons.star_rounded, size: 13, color: Colors.white),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: BayHopText.body(
              size: 11,
              weight: FontWeight.w600,
              color: Colors.white,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

/// The "Step-by-step" / "Hide steps" affordance under a journey summary.
class TransitStepsToggleHint extends StatelessWidget {
  const TransitStepsToggleHint({required this.open, super.key});

  /// Whether the step list is currently expanded.
  final bool open;

  @override
  Widget build(BuildContext context) {
    final color = open ? BayHopColors.faint : BayHopColors.aiBlue;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          open ? 'Hide steps' : 'Step-by-step',
          style: BayHopText.body(
            size: 12,
            weight: FontWeight.w600,
            color: color,
          ),
        ),
        const SizedBox(width: 5),
        Icon(
          open
              ? Icons.keyboard_arrow_up_rounded
              : Icons.keyboard_arrow_down_rounded,
          size: 16,
          color: color,
        ),
      ],
    );
  }
}

/// The expanded step-by-step timeline: one railed row per origin, ride,
/// change, walk, and destination step.
class TransitJourneySteps extends StatelessWidget {
  const TransitJourneySteps({required this.timeline, super.key});

  final TransitTimeline timeline;

  @override
  Widget build(BuildContext context) {
    final steps = timeline.steps;
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: BayHopColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          children: [
            for (var i = 0; i < steps.length; i++)
              _StepRow(
                step: steps[i],
                isFirst: i == 0,
                isLast: i == steps.length - 1,
              ),
          ],
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.step,
    required this.isFirst,
    required this.isLast,
  });

  final TransitTimelineStep step;
  final bool isFirst;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final line = step.resolvedLine;
    final spec = _RailSpec.forStep(step.kind, line.color);
    final detail = _detailFor(line);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 42,
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                _timeLabel(),
                textAlign: TextAlign.right,
                style: BayHopText.mono(
                  size: 11,
                  color: const Color(0xFF59626A),
                ),
              ),
            ),
          ),
          const SizedBox(width: 11),
          SizedBox(
            width: 16,
            child: CustomPaint(
              painter: _StepRailPainter(
                spec: spec,
                isFirst: isFirst,
                isLast: isLast,
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _titleFor(),
                    style: BayHopText.body(weight: FontWeight.w600),
                  ),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      detail,
                      style: BayHopText.body(
                        size: 12.5,
                        color: BayHopColors.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Design convention: ride rows show a relative duration in the time column,
  // every other kind shows its clock time.
  String _timeLabel() {
    if (step.kind == TransitTimelineStepKind.ride) {
      return '${step.minutes} min';
    }
    return step.time;
  }

  String _titleFor() {
    return switch (step.kind) {
      TransitTimelineStepKind.origin => 'Depart ${step.station}',
      TransitTimelineStepKind.destination => 'Arrive ${step.station}',
      TransitTimelineStepKind.ride => 'Ride to ${step.to}',
      TransitTimelineStepKind.change => 'Change at ${step.station}',
      TransitTimelineStepKind.walk => 'Walk to ${step.to}',
    };
  }

  String _detailFor(TransitLine line) {
    switch (step.kind) {
      case TransitTimelineStepKind.ride:
        final lineText = '${line.operatorName} ${line.label}'.trim();
        final stopsText = step.stops == null ? '' : '${step.stops} stops · ';
        return '$lineText · $stopsText${step.minutes} min';
      case TransitTimelineStepKind.change:
      case TransitTimelineStepKind.walk:
        return '${step.minutes} min';
      case TransitTimelineStepKind.origin:
      case TransitTimelineStepKind.destination:
        return '';
    }
  }
}

class _RailSpec {
  const _RailSpec({
    required this.railColor,
    required this.dashed,
    required this.nodeRadius,
    required this.nodeBorder,
  });

  factory _RailSpec.forStep(TransitTimelineStepKind kind, Color lineColor) {
    const dashGray = Color(0xFFC6CDD2);
    return switch (kind) {
      TransitTimelineStepKind.ride => _RailSpec(
        railColor: lineColor,
        dashed: false,
        nodeRadius: 0,
        nodeBorder: Colors.transparent,
      ),
      TransitTimelineStepKind.change => const _RailSpec(
        railColor: dashGray,
        dashed: true,
        nodeRadius: 7,
        nodeBorder: Color(0xFF2A3036),
      ),
      TransitTimelineStepKind.walk => const _RailSpec(
        railColor: dashGray,
        dashed: true,
        nodeRadius: 5.5,
        nodeBorder: Color(0xFFAAB2B8),
      ),
      TransitTimelineStepKind.origin ||
      TransitTimelineStepKind.destination => _RailSpec(
        railColor: lineColor,
        dashed: false,
        nodeRadius: 7,
        nodeBorder: lineColor,
      ),
    };
  }

  final Color railColor;
  final bool dashed;
  final double nodeRadius;
  final Color nodeBorder;
}

class _StepRailPainter extends CustomPainter {
  const _StepRailPainter({
    required this.spec,
    required this.isFirst,
    required this.isLast,
  });

  final _RailSpec spec;
  final bool isFirst;
  final bool isLast;

  static const double _nodeY = 9;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final top = isFirst ? _nodeY : 0.0;
    final bottom = isLast ? _nodeY : size.height;

    if (spec.dashed) {
      // Dashes (3px wide, ~5px on / 5px off) to match the design rail.
      final paint = Paint()
        ..color = spec.railColor
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var y = top; y < bottom; y += 10) {
        final end = (y + 5 > bottom) ? bottom : y + 5;
        canvas.drawLine(Offset(cx, y), Offset(cx, end), paint);
      }
    } else {
      final paint = Paint()
        ..color = spec.railColor
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(cx, top), Offset(cx, bottom), paint);
    }

    if (spec.nodeRadius > 0) {
      canvas
        ..drawCircle(
          Offset(cx, _nodeY),
          spec.nodeRadius,
          Paint()..color = BayHopColors.surface,
        )
        ..drawCircle(
          Offset(cx, _nodeY),
          spec.nodeRadius - 1.5,
          Paint()
            ..color = spec.nodeBorder
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
    }
  }

  @override
  bool shouldRepaint(_StepRailPainter old) =>
      old.spec != spec || old.isFirst != isFirst || old.isLast != isLast;
}

/// The at-a-glance journey diagram: one labeled chip per leg, in trip order.
/// Ride chips carry the line color and name ("BART Red · 58m"), walk chips a
/// walking icon and minutes, and changes render as a small arrow so transfers
/// read without expanding the step list.
class TransitLegChips extends StatelessWidget {
  const TransitLegChips({required this.legs, super.key});

  final List<TransitLeg> legs;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final leg in legs)
          switch (leg.type) {
            TransitLegType.ride => _RideChip(leg: leg),
            TransitLegType.walk => _WalkChip(minutes: leg.minutes),
            TransitLegType.change => const Icon(
              Icons.arrow_forward_rounded,
              size: 13,
              color: BayHopColors.faint,
            ),
          },
      ],
    );
  }
}

class _RideChip extends StatelessWidget {
  const _RideChip({required this.leg});

  final TransitLeg leg;

  @override
  Widget build(BuildContext context) {
    final line = leg.resolvedLine;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: line.color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        _rideChipLabel(line, leg.minutes),
        style: BayHopText.body(
          size: 11.5,
          weight: FontWeight.w700,
          color: line.textColor,
          height: 1.1,
        ),
      ),
    );
  }
}

String _rideChipLabel(TransitLine line, int minutes) {
  final name = _shortLineName(line);
  // Avoid "Caltrain Caltrain": only prefix the operator when the line name
  // doesn't already carry it.
  final title = name.toLowerCase().startsWith(line.operatorName.toLowerCase())
      ? name
      : '${line.operatorName} $name'.trim();
  return minutes > 0 ? '$title · ${minutes}m' : title;
}

class _WalkChip extends StatelessWidget {
  const _WalkChip({required this.minutes});

  final int minutes;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.directions_walk_rounded,
            size: 13,
            color: BayHopColors.muted,
          ),
          const SizedBox(width: 3),
          Text(
            '$minutes min',
            style: BayHopText.body(
              size: 11.5,
              weight: FontWeight.w600,
              color: BayHopColors.muted,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }
}

/// A departures board: a station header with a live/planned status, then a
/// white list of upcoming departures with line bullets and minute counts.
class TransitDeparturesCard extends StatelessWidget {
  const TransitDeparturesCard({
    required this.station,
    required this.departures,
    this.live = false,
    this.statusLabel,
    super.key,
  });

  factory TransitDeparturesCard.fromJson(Map<String, Object?> json) {
    return TransitDeparturesCard(
      station: json_value.string(json['station'], 'Station'),
      live: json_value.boolean(json['live'], fallback: false),
      statusLabel: json_value.nullableString(json['statusLabel']),
      departures: json_value
          .mapList(
            json['list'],
          )
          .map(TransitDeparture.fromJson)
          .toList(),
    );
  }

  factory TransitDeparturesCard.fromBartBoard(
    LiveDepartureBoard board, {
    String? statusLabel,
  }) {
    return TransitDeparturesCard(
      station: board.station,
      live: board.live,
      statusLabel: statusLabel ?? board.statusLabel,
      departures: [
        for (final departure in board.departures)
          TransitDeparture(
            line: departure.line,
            destination: departure.destination,
            platform: departure.platform,
            minutes: departure.minutes,
            live: departure.live,
            lineLabel: departure.lineLabel,
            operatorName: departure.operatorName,
            operatorId: departure.operatorId,
            mode: departure.mode,
            serviceTime: departure.serviceTime,
            serviceTimeKind: departure.serviceTimeKind,
            timeStatusLabel: departure.timeStatusLabel,
            lineColorHex: departure.lineColorHex,
          ),
      ],
    );
  }

  final String station;
  final List<TransitDeparture> departures;
  final bool live;
  final String? statusLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    station,
                    style: BayHopText.display(size: 23),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Upcoming departures',
                    style: BayHopText.body(size: 12, color: BayHopColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: live && statusLabel == null
                  ? const TransitLivePill()
                  : _MutedStatusChip(label: statusLabel ?? 'Planned'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        DecoratedBox(
          decoration: bayHopCardDecoration(radius: 18),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Column(
              children: [
                for (final departure in departures)
                  _DepartureRow(departure: departure),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DepartureRow extends StatelessWidget {
  const _DepartureRow({required this.departure});

  final TransitDeparture departure;

  @override
  Widget build(BuildContext context) {
    final line = departure.resolvedLine;
    final subline = _departureSubline(departure, line);

    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: BayHopColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            BayHopLineBullet(
              label: _shortLineName(line),
              color: line.color,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    departure.destination,
                    overflow: TextOverflow.ellipsis,
                    style: BayHopText.body(weight: FontWeight.w600),
                  ),
                  if (subline.isNotEmpty) ...[
                    const SizedBox(height: 1),
                    Text(
                      subline,
                      overflow: TextOverflow.ellipsis,
                      style: BayHopText.body(
                        size: 11,
                        color: BayHopColors.faint,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            _DepartureEta(departure: departure),
          ],
        ),
      ),
    );
  }
}

class _DepartureEta extends StatelessWidget {
  const _DepartureEta({required this.departure});

  final TransitDeparture departure;

  @override
  Widget build(BuildContext context) {
    final serviceTime = departure.serviceTime;
    if (serviceTime != null && _hasExactServiceClock(departure)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _formatServiceTime(serviceTime),
            style: BayHopText.mono(
              size: 18,
              weight: FontWeight.w700,
              color: BayHopColors.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            _serviceTimeSubLabel(departure),
            style: BayHopText.body(size: 11, color: BayHopColors.faint),
          ),
        ],
      );
    }

    final minutes = departure.minutes;
    if (minutes <= 0) {
      return Text(
        'Now',
        style: BayHopText.mono(
          size: 18,
          weight: FontWeight.w700,
          color: BayHopColors.aiBlue,
        ),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          '$minutes',
          style: BayHopText.mono(
            size: 25,
            weight: FontWeight.w700,
            color: BayHopColors.ink,
          ),
        ),
        const SizedBox(width: 3),
        Text(
          'min',
          style: BayHopText.body(size: 11, color: BayHopColors.faint),
        ),
      ],
    );
  }
}

/// A service-status card: a colored line badge, a tone-coded status, and a
/// short plain-language detail.
class TransitAlertCard extends StatelessWidget {
  const TransitAlertCard({
    required this.line,
    required this.status,
    required this.detail,
    this.updated,
    this.lineColor = '',
    this.lineLabel = '',
    super.key,
  });

  factory TransitAlertCard.fromJson(Map<String, Object?> json) {
    return TransitAlertCard(
      line: json_value.string(json['line'], 'bart-yellow'),
      status: json_value.string(json['status'], 'good'),
      detail: json_value.string(json['detail']),
      updated: json_value.nullableString(json['updated']),
      lineColor: json_value.string(json['lineColor']),
      lineLabel: json_value.string(json['lineLabel']),
    );
  }

  final String line;
  final String status;
  final String detail;
  final String? updated;
  final String lineColor;
  final String lineLabel;

  @override
  Widget build(BuildContext context) {
    final transitLine = resolvedLineFor(
      id: line,
      colorHex: lineColor,
      label: lineLabel,
    );
    final info = _AlertStatusInfo.fromStatus(status);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: bayHopCardDecoration(radius: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: transitLine.color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  transitLine.label,
                  style: BayHopText.body(
                    size: 12,
                    weight: FontWeight.w700,
                    color: BayHopColors.contrastOn(transitLine.color),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: info.dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        info.label,
                        style: BayHopText.body(
                          size: 15,
                          weight: FontWeight.w700,
                          color: info.textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (detail.isNotEmpty) ...[
            const SizedBox(height: 13),
            Text(
              detail,
              style: BayHopText.body(
                size: 14.5,
                color: BayHopColors.ink2,
                height: 1.5,
              ),
            ),
          ],
          if (updated != null && updated!.isNotEmpty) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                const TransitStatusDot(color: BayHopColors.live),
                const SizedBox(width: 7),
                Text(
                  'Updated $updated',
                  style: BayHopText.mono(
                    size: 11,
                    weight: FontWeight.w500,
                    color: BayHopColors.faint,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

enum TransitNoteTone { neutral, warning }

/// A soft tinted note for fares, transfers, or live-data caveats.
class TransitNoteCard extends StatelessWidget {
  const TransitNoteCard({
    required this.text,
    this.tone = TransitNoteTone.neutral,
    super.key,
  });

  factory TransitNoteCard.fromJson(Map<String, Object?> json) {
    final tone = json_value.string(json['tone']) == 'warning'
        ? TransitNoteTone.warning
        : TransitNoteTone.neutral;
    return TransitNoteCard(text: json_value.string(json['text']), tone: tone);
  }

  final String text;
  final TransitNoteTone tone;

  @override
  Widget build(BuildContext context) {
    final warning = tone == TransitNoteTone.warning;
    final accent = warning ? BayHopColors.warn : BayHopColors.aiBlue;
    final textColor = warning ? BayHopColors.warnText : BayHopColors.ink2;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
            color: accent,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: BayHopText.body(
                weight: FontWeight.w600,
                color: textColor,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Data models — parsed from model output; shared by the cards above.
// ---------------------------------------------------------------------------

// ---------------------------------------------------------------------------
// Presentation helpers shared by the cards.
// ---------------------------------------------------------------------------

String _shortLineName(TransitLine line) {
  final label = line.label;
  if (label.endsWith(' Line')) {
    return label.substring(0, label.length - ' Line'.length);
  }
  return label;
}

String _departureSubline(TransitDeparture departure, TransitLine line) {
  final parts = <String>[];

  void add(String? value) {
    final text = value?.trim();
    if (text == null || text.isEmpty) return;
    final duplicate = parts.any(
      (part) => part.toLowerCase() == text.toLowerCase(),
    );
    if (!duplicate) parts.add(text);
  }

  add(departure.lineLabel ?? line.label);
  add(departure.operatorName ?? line.operatorName);
  add(departure.mode);
  if (departure.platform != null) add('Plat ${departure.platform}');

  return parts.join(' - ');
}

String _serviceTimeSubLabel(TransitDeparture departure) {
  final label = departure.timeStatusLabel?.trim();
  if (label == null || label.isEmpty) return departure.etaLabel;
  return '$label - ${departure.etaLabel}';
}

bool _hasExactServiceClock(TransitDeparture departure) {
  final kind = departure.serviceTimeKind?.trim().toLowerCase();
  return kind != 'relativedepartureminutes';
}

/// The pulsing green LIVE tag shown on real-time departure rows.
class TransitLivePill extends StatelessWidget {
  const TransitLivePill({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const TransitStatusDot(color: BayHopColors.live),
        const SizedBox(width: 6),
        Text(
          'LIVE',
          style: BayHopText.body(
            size: 11,
            weight: FontWeight.w700,
            color: BayHopColors.live,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

/// A small glowing status dot tinted with [color].
class TransitStatusDot extends StatelessWidget {
  const TransitStatusDot({required this.color, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.18), spreadRadius: 3),
        ],
      ),
    );
  }
}

class _MutedStatusChip extends StatelessWidget {
  const _MutedStatusChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: BayHopText.body(
          size: 11.5,
          weight: FontWeight.w700,
          color: BayHopColors.muted,
        ),
      ),
    );
  }
}

class _AlertStatusInfo {
  const _AlertStatusInfo({
    required this.label,
    required this.dotColor,
    required this.textColor,
  });

  factory _AlertStatusInfo.fromStatus(String status) {
    return switch (status) {
      'major' => const _AlertStatusInfo(
        label: 'Major disruption',
        dotColor: BayHopColors.severe,
        textColor: BayHopColors.severeText,
      ),
      'minor' => const _AlertStatusInfo(
        label: 'Minor delays',
        dotColor: BayHopColors.warn,
        textColor: BayHopColors.warnText,
      ),
      _ => const _AlertStatusInfo(
        label: 'Good service',
        dotColor: BayHopColors.good,
        textColor: BayHopColors.good,
      ),
    };
  }

  final String label;
  final Color dotColor;
  final Color textColor;
}

String _formatServiceTime(DateTime serviceTime) {
  final local = serviceTime.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}
