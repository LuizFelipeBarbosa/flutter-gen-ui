import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

typedef _C = BayHopColors;

class ContextChipRow extends StatelessWidget {
  const ContextChipRow({
    required this.chips,
    required this.onAction,
    super.key,
  });
  factory ContextChipRow.fromContext(CatalogItemContext ctx) => ContextChipRow(
    chips: j.stringList(j.map(ctx.data)['chips']).take(8).toList(),
    onAction: exploreActionDispatcher(ctx),
  );
  final List<String> chips;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) => exStrip(38, chips.length, (_, i) {
    final c = chips[i];
    final ins = 'Lean into "$c" for the next suggestions.';
    void f() => onAction('regenerate', {'instruction': ins, 'label': c});
    return exChip(c, f, bg: _tint(c), st: exSt(12.5, _C.ink, .w600));
  });
}

class RegenerationAction {
  const RegenerationAction({required this.label, required this.instruction});
  factory RegenerationAction.fromJson(JsonMap m) => RegenerationAction(
    label: j.string(m['label']),
    instruction: j.string(m['instruction']),
  );
  final String label;
  final String instruction;
}

class RegenerationActions extends StatelessWidget {
  const RegenerationActions({
    required this.actions,
    required this.onAction,
    super.key,
  });
  factory RegenerationActions.fromContext(CatalogItemContext ctx) {
    final raw = j.mapList(j.map(ctx.data)['actions']).take(8);
    return RegenerationActions(
      actions: [for (final m in raw) RegenerationAction.fromJson(m)],
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final List<RegenerationAction> actions;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) => exStrip(40, actions.length, (_, i) {
    final a = actions[i];
    final d = {'instruction': a.instruction, 'label': a.label};
    void f() => onAction('regenerate', d);
    return exChip(a.label, f, ic: Icons.auto_awesome_rounded);
  });
}

class ContextInfoPanel extends StatelessWidget {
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
  factory ContextInfoPanel.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return ContextInfoPanel(
      weatherLabel: j.nullableString(m['weatherLabel']),
      localTimeLabel: j.nullableString(m['localTimeLabel']),
      dayNote: j.nullableString(m['dayNote']),
      crowdNote: j.nullableString(m['crowdNote']),
      safetyNote: j.nullableString(m['safetyNote']),
      accessibilityNote: j.nullableString(m['accessibilityNote']),
      sources: j.stringList(m['sources']).take(4).toList(),
      tone: j.string(m['tone'], 'info'),
      text: j.nullableString(m['text']),
    );
  }
  final String? weatherLabel;
  final String? localTimeLabel;
  final String? dayNote;
  final String? crowdNote;
  final String? safetyNote;
  final String? accessibilityNote;
  final List<String> sources;
  final String tone;
  final String? text;
  @override
  Widget build(BuildContext context) {
    final warn = tone.trim().toLowerCase() == 'warning';
    final acc = warn ? _C.warn : _C.aiBlue;
    final c = ExploreContextScope.maybeOf(context);
    final t = c?.cityLocalTime;
    final tm = t == null ? localTimeLabel : j.formatLocalDayTime(t);
    final st = exSt(12.5, _C.ink2, .w500, 1.3);
    final rows = [
      (Icons.wb_sunny_rounded, c?.weather?.promptLabel ?? weatherLabel),
      (Icons.schedule_rounded, tm),
      (Icons.event_rounded, dayNote),
      (Icons.groups_rounded, crowdNote),
      (Icons.shield_rounded, safetyNote),
      (Icons.accessible_rounded, accessibilityNote),
    ];
    final d = warn ? Icons.warning_amber_rounded : Icons.info_outline_rounded;
    final src = sources.map((s) => _src[s] ?? s).join(' · ');
    final tx = text == null ? null : exE(Text(text!, style: BayHopText.ink2));
    final kids = <Widget>[
      exRow([exIc(d, 18, acc), ?tx], 8),
      for (final (i, v) in rows)
        if (v != null)
          ExploreFactRow(icon: i, value: v, iconSize: 15, textStyle: st),
      if (sources.isNotEmpty) Text('Sources: $src', style: BayHopText.faint),
    ];
    final bd = exE(exPad(exCol(kids, 8), 14));
    final r = exRowS([Container(width: 4, color: acc), bd]);
    return exCard0(IntrinsicHeight(child: r));
  }
}

Color _tint(String s) {
  bool h(String k) => k.split('|').any(s.toLowerCase().contains);
  if (h('rain|indoor|cozy')) return _C.aiBlue.withValues(alpha: 0.12);
  if (h('cheap|free|budget')) return _C.good.withValues(alpha: 0.12);
  if (h('scenic|view|sunny')) return _C.aiPurple.withValues(alpha: 0.12);
  return h('night|late') ? _C.ink.withValues(alpha: 0.08) : _C.chipBg;
}

const Map<String, String> _src = {
  'google_places': 'Google Places',
  'google_routes': 'Google Routes',
  'open_meteo': 'Open-Meteo',
  'model_estimate': 'model estimate',
};
