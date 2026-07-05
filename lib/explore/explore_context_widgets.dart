import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/_json.dart' as json_value;
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// A horizontal strip of tappable context chips (weather/budget/vibe cues)
/// that ask the model to lean into that theme for the next suggestions.
class ContextChipRow extends StatelessWidget {
  /// Creates a [ContextChipRow].
  const ContextChipRow({
    required this.chips,
    required this.onAction,
    super.key,
  });

  /// Builds a [ContextChipRow] from a catalog item's JSON data.
  factory ContextChipRow.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return ContextChipRow(
      chips: _stringList(json['chips']).take(8).toList(growable: false),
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

  /// The chip labels, 1-8 entries.
  final List<String> chips;

  /// Called with `'regenerate'` and an instruction/label context when a
  /// chip is tapped.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();

    return BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: chips.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final chip = chips[index];
            return ActionChip(
              label: Text(chip),
              labelStyle: BayHopText.body(
                size: 12.5,
                weight: FontWeight.w600,
              ),
              backgroundColor: _chipTintFor(chip),
              visualDensity: VisualDensity.compact,
              onPressed: () => onAction('regenerate', {
                'instruction': 'Lean into "$chip" for the next suggestions.',
                'label': chip,
              }),
            );
          },
        ),
      ),
    );
  }
}

/// A single regeneration suggestion offered by [RegenerationActions].
class RegenerationAction {
  /// Creates a [RegenerationAction].
  const RegenerationAction({required this.label, required this.instruction});

  /// Parses a [RegenerationAction] from JSON.
  factory RegenerationAction.fromJson(JsonMap json) {
    return RegenerationAction(
      label: _string(json['label']),
      instruction: _string(json['instruction']),
    );
  }

  /// The short label shown on the chip.
  final String label;

  /// The instruction sent to the model when the chip is tapped.
  final String instruction;
}

/// A horizontal strip of "regenerate with this instruction" action chips.
class RegenerationActions extends StatelessWidget {
  /// Creates a [RegenerationActions] strip.
  const RegenerationActions({
    required this.actions,
    required this.onAction,
    super.key,
  });

  /// Builds a [RegenerationActions] strip from a catalog item's JSON data.
  factory RegenerationActions.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return RegenerationActions(
      actions: [
        for (final item in _mapList(json['actions']))
          RegenerationAction.fromJson(item),
      ].take(8).toList(growable: false),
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

  /// The 2-8 regeneration suggestions.
  final List<RegenerationAction> actions;

  /// Called with `'regenerate'` and an instruction/label context when an
  /// action chip is tapped.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();

    return BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final action = actions[index];
            return ActionChip(
              avatar: const Icon(Icons.auto_awesome_rounded, size: 15),
              label: Text(action.label),
              visualDensity: VisualDensity.compact,
              onPressed: () => onAction('regenerate', {
                'instruction': action.instruction,
                'label': action.label,
              }),
            );
          },
        ),
      ),
    );
  }
}

/// Renders a fact's value, replacing it with a muted italic `Unknown` (never
/// hidden, never bold) when the model marked it `'unknown'`.
class _FactValue extends StatelessWidget {
  const _FactValue(this.value, {this.style});

  final String value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? BayHopText.body(size: 12.5, color: BayHopColors.ink2);
    if (value.trim().toLowerCase() != 'unknown') {
      return Text(value, style: base);
    }

    return Text(
      'Unknown',
      style: base.copyWith(
        color: BayHopColors.muted,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

class _NoteRow extends StatelessWidget {
  const _NoteRow({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: BayHopColors.muted),
        const SizedBox(width: 8),
        Expanded(
          child: _FactValue(
            value,
            style: BayHopText.body(
              size: 12.5,
              color: BayHopColors.ink2,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

/// A grounded context card surfacing live weather/time plus day, crowd,
/// safety, and accessibility notes, with a sources footer.
class ContextInfoPanel extends StatelessWidget {
  /// Creates a [ContextInfoPanel].
  const ContextInfoPanel({
    this.weatherLabel,
    this.localTimeLabel,
    this.dayNote,
    this.crowdNote,
    this.safetyNote,
    this.accessibilityNote,
    this.sources = const [],
    this.tone = 'info',
    this.text,
    super.key,
  });

  /// Builds a [ContextInfoPanel] from a catalog item's JSON data.
  factory ContextInfoPanel.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return ContextInfoPanel(
      weatherLabel: _nullableString(json['weatherLabel']),
      localTimeLabel: _nullableString(json['localTimeLabel']),
      dayNote: _nullableString(json['dayNote']),
      crowdNote: _nullableString(json['crowdNote']),
      safetyNote: _nullableString(json['safetyNote']),
      accessibilityNote: _nullableString(json['accessibilityNote']),
      sources: _stringList(json['sources']).take(4).toList(growable: false),
      tone: _string(json['tone'], 'info'),
      text: _nullableString(json['text']),
    );
  }

  /// A model-drafted weather label, overwritten by the live value when an
  /// [ExploreContextScope] is available.
  final String? weatherLabel;

  /// A model-drafted local-time label, overwritten by the live value when
  /// an [ExploreContextScope] is available.
  final String? localTimeLabel;

  /// A short note about the day (holidays, events), subject to the
  /// "unknown" convention.
  final String? dayNote;

  /// A short note about expected crowds, subject to the "unknown"
  /// convention.
  final String? crowdNote;

  /// A short safety note, subject to the "unknown" convention.
  final String? safetyNote;

  /// A short accessibility note, subject to the "unknown" convention.
  final String? accessibilityNote;

  /// Up to four data source ids: `google_places`, `google_routes`,
  /// `open_meteo`, or `model_estimate`.
  final List<String> sources;

  /// The panel's tone: `info` or `warning`.
  final String tone;

  /// An optional paragraph shown above the fact rows.
  final String? text;

  @override
  Widget build(BuildContext context) {
    final warning = tone.trim().toLowerCase() == 'warning';
    final accent = warning ? BayHopColors.warn : BayHopColors.aiBlue;

    final controller = ExploreContextScope.maybeOf(context);
    final liveWeather = controller?.weather?.promptLabel;
    final liveLocalTime = controller?.cityLocalTime;
    final resolvedWeather = liveWeather ?? weatherLabel;
    final resolvedLocalTime = liveLocalTime == null
        ? localTimeLabel
        : _formatLocalDayTime(liveLocalTime);

    final rows = <Widget>[
      if (resolvedWeather != null)
        _NoteRow(icon: Icons.wb_sunny_rounded, value: resolvedWeather),
      if (resolvedLocalTime != null)
        _NoteRow(icon: Icons.schedule_rounded, value: resolvedLocalTime),
      if (dayNote != null) _NoteRow(icon: Icons.event_rounded, value: dayNote!),
      if (crowdNote != null)
        _NoteRow(icon: Icons.groups_rounded, value: crowdNote!),
      if (safetyNote != null)
        _NoteRow(icon: Icons.shield_rounded, value: safetyNote!),
      if (accessibilityNote != null)
        _NoteRow(icon: Icons.accessible_rounded, value: accessibilityNote!),
    ];

    return Container(
      width: double.infinity,
      decoration: bayHopCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          warning
                              ? Icons.warning_amber_rounded
                              : Icons.info_outline_rounded,
                          size: 18,
                          color: accent,
                        ),
                        if (text != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              text!,
                              style: BayHopText.body(
                                color: BayHopColors.ink2,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (rows.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      for (var index = 0; index < rows.length; index++)
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: index == rows.length - 1 ? 0 : 7,
                          ),
                          child: rows[index],
                        ),
                    ],
                    if (sources.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Sources: ${_sourceLabels(sources).join(' · ')}',
                        style: BayHopText.body(
                          size: 11,
                          color: BayHopColors.faint,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Keyword tint + source label + JSON helpers (unchanged behavior).
// ---------------------------------------------------------------------------

Color _chipTintFor(String label) {
  final lower = label.toLowerCase();
  if (_matchesAny(lower, const ['rain', 'indoor', 'cozy'])) {
    return BayHopColors.aiBlue.withValues(alpha: 0.12);
  }
  if (_matchesAny(lower, const ['cheap', 'free', 'budget'])) {
    return BayHopColors.good.withValues(alpha: 0.12);
  }
  if (_matchesAny(lower, const ['scenic', 'view', 'sunny'])) {
    return BayHopColors.aiPurple.withValues(alpha: 0.12);
  }
  if (_matchesAny(lower, const ['night', 'late'])) {
    return BayHopColors.ink.withValues(alpha: 0.08);
  }
  return BayHopColors.chipBg;
}

bool _matchesAny(String value, List<String> keywords) =>
    keywords.any(value.contains);

List<String> _sourceLabels(List<String> sources) {
  return [for (final source in sources) _sourceLabel(source)];
}

String _sourceLabel(String source) {
  return switch (source) {
    'google_places' => 'Google Places',
    'google_routes' => 'Google Routes',
    'open_meteo' => 'Open-Meteo',
    'model_estimate' => 'model estimate',
    _ => source,
  };
}

const List<String> _weekdayAbbreviations = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String _formatLocalDayTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '${_weekdayAbbreviations[time.weekday - 1]} $hour:$minute';
}

String _string(Object? value, [String fallback = '']) =>
    json_value.string(value, fallback);

String? _nullableString(Object? value) => json_value.nullableString(value);

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value) ?_nullableString(item),
  ];
}

List<JsonMap> _mapList(Object? value) => json_value.mapList(value);
