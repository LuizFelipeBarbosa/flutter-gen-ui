import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;

class ContextChipRow extends StatelessWidget {
  const ContextChipRow({
    required this.chips,
    required this.onAction,
    super.key,
  });
  factory ContextChipRow.fromContext(CatalogItemContext ctx) => ContextChipRow(
    chips: j.stringList(j.map(ctx.data)['chips']).take(6).toList(),
    onAction: exploreActionDispatcher(ctx),
  );
  final List<String> chips;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) => exStrip(36, chips.length, (_, i) {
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
    final raw = j.mapList(j.map(ctx.data)['actions']).take(6);
    return RegenerationActions(
      actions: [for (final m in raw) RegenerationAction.fromJson(m)],
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final List<RegenerationAction> actions;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) => exStrip(38, actions.length, (_, i) {
    final a = actions[i];
    final d = {'instruction': a.instruction, 'label': a.label};
    void f() => onAction('regenerate', d);
    return exChip(a.label, f, ic: PhosphorIconsRegular.slidersHorizontal);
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
    final acc = warn ? _C.warnText : _C.teal;
    final bg = warn ? _C.warnSurface : _C.surfaceSubtle;
    final bd = warn ? const Color(0xFFE7D3AA) : _C.hairline;
    final c = ExploreContextScope.maybeOf(context);
    final t = c?.cityLocalTime;
    final tm = t == null ? localTimeLabel : j.formatLocalDayTime(t);
    final st = exSt(13, _C.ink2, .w500, 1.35);
    final rows = [
      (PhosphorIconsRegular.sun, c?.weather?.promptLabel ?? weatherLabel),
      (PhosphorIconsRegular.clock, tm),
      (PhosphorIconsRegular.calendarBlank, dayNote),
      (PhosphorIconsRegular.users, crowdNote),
      (PhosphorIconsRegular.shieldCheck, safetyNote),
      (PhosphorIconsRegular.wheelchair, accessibilityNote),
    ];
    final d = warn ? PhosphorIconsRegular.warning : PhosphorIconsRegular.info;
    final src = sources.map((s) => _src[s] ?? s).join(' · ');
    final tx = text == null ? null : exE(Text(text!, style: BayHopText.ink2));
    final visibleRows = [
      for (final (i, v) in rows)
        if (v != null && !isUnknownFact(v))
          ExploreFactRow(icon: i, value: v, iconSize: 15, textStyle: st),
    ];
    final kids = <Widget>[
      if (tx != null)
        exRow([exIc(d, 17, acc), tx], 8)
      else if (visibleRows.isEmpty)
        exRow(
          [exIc(d, 17, acc), Text('Local notes', style: BayHopText.bold)],
          8,
        ),
      ...visibleRows,
      if (sources.isNotEmpty) Text('Sources: $src', style: BayHopText.faint),
    ];
    return Container(
      width: .infinity,
      padding: const EdgeInsets.all(14),
      decoration: bayHopSquircleDecoration(
        color: bg,
        radius: 14,
        borderColor: bd,
      ),
      child: exCol(kids, 8),
    );
  }
}

Color _tint(String s) {
  bool h(String k) => k.split('|').any(s.toLowerCase().contains);
  if (h('rain|indoor|cozy')) return _C.tealSoft;
  if (h('cheap|free|budget')) return _C.good.withValues(alpha: 0.12);
  if (h('scenic|view|sunny')) return _C.accentSoft;
  return h('night|late') ? _C.ink.withValues(alpha: 0.08) : _C.surface;
}

const Map<String, String> _src = {
  'google_places': 'Google Places',
  'google_routes': 'Google Routes',
  'open_meteo': 'Open-Meteo',
  'model_estimate': 'BayHop estimate',
};
