import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;

const String creativeCatalogRules = '''
Creative composition primitives:
- SectionCard is a composable container that groups child component IDs ("children") under a titled, badged, or collapsible card. Use it to organize multi-part answers or expandable tips.
- ComparisonMatrix compares 2-4 options side-by-side across 2-6 criteria rows (transit time, vibe, budget, indoor/outdoor, transfers) with an optional highlighted recommendation and tap-to-pick CTA.
- StatStrip displays 2-4 compact scannable KPI tiles (duration, stops, walk, fare, weather) at the top or inside a SectionCard.
- QuickBuilderCard renders an interactive chip/slider builder for broad or open-ended requests ("What's the vibe tonight?") so the user can pick preferences and tap to generate a tailored plan.
''';

final List<CatalogItem> creativeCatalogItems = [
  sectionCardItem,
  comparisonMatrixItem,
  statStripItem,
  quickBuilderCardItem,
];

final CatalogItem sectionCardItem = CatalogItem(
  name: 'SectionCard',
  dataSchema: S.object(
    description:
        'Composable container grouping child component IDs with optional '
        'badge, tone, and collapsible toggle.',
    properties: {
      'title': S.string(),
      'subtitle': S.string(),
      'badge': S.string(),
      'tone': S.string(enumValues: const ['neutral', 'ai', 'highlight']),
      'collapsible': S.boolean(),
      'initiallyExpanded': S.boolean(),
      'children': S.list(items: S.string(), minItems: 1, maxItems: 8),
    },
    required: const ['title', 'children'],
  ),
  widgetBuilder: SectionCard.fromContext,
  exampleData: [
    () =>
        '''[{"id":"root","component":"SectionCard","title":"Rainy backup plan","badge":"Indoor","tone":"ai","collapsible":true,"initiallyExpanded":true,"children":["tip"]},{"id":"tip","component":"Text","text":"Swap outdoor overlooks for covered arcades and galleries."}]''',
  ],
);

final CatalogItem comparisonMatrixItem = CatalogItem(
  name: 'ComparisonMatrix',
  dataSchema: S.object(
    description:
        'Side-by-side comparison of 2-4 options across custom criteria rows '
        'with optional recommendation and tap-to-pick buttons.',
    properties: {
      'title': S.string(),
      'subtitle': S.string(),
      'recommendation': S.string(),
      'options': S.list(
        minItems: 2,
        maxItems: 4,
        items: S.object(
          properties: {
            'id': S.string(),
            'label': S.string(),
            'badge': S.string(),
            'highlight': S.boolean(),
            'query': S.string(),
            'actionName': S.string(
              enumValues: const ['open_experience', 'open_place', 'follow_up'],
            ),
          },
          required: const ['label'],
        ),
      ),
      'rows': S.list(
        minItems: 2,
        maxItems: 6,
        items: S.object(
          properties: {
            'label': S.string(),
            'values': S.list(items: S.string(), minItems: 2, maxItems: 4),
          },
          required: const ['label', 'values'],
        ),
      ),
    },
    required: const ['title', 'options', 'rows'],
  ),
  widgetBuilder: ComparisonMatrix.fromContext,
  exampleData: [
    () =>
        '''[{"id":"root","component":"ComparisonMatrix","title":"Mission vs. North Beach tonight","options":[{"label":"Mission","badge":"Lively","highlight":true,"query":"Build a Mission evening food crawl","actionName":"open_experience"},{"label":"North Beach","badge":"Classic","query":"Build a North Beach evening walk","actionName":"open_experience"}],"rows":[{"label":"Transit","values":["Direct BART","Bus / T-Third"]},{"label":"Vibe","values":["Murals & tacos","Cafes & bookshops"]}],"recommendation":"Pick Mission for fastest BART access."}]''',
  ],
);

final CatalogItem statStripItem = CatalogItem(
  name: 'StatStrip',
  dataSchema: S.object(
    description: 'Compact strip of 2-4 scannable KPI/metric tiles.',
    properties: {
      'title': S.string(),
      'items': S.list(
        minItems: 2,
        maxItems: 4,
        items: S.object(
          properties: {
            'label': S.string(),
            'value': S.string(),
            'icon': S.string(
              enumValues: const [
                'time',
                'walk',
                'money',
                'transit',
                'weather',
                'stops',
                'spark',
                'star',
              ],
            ),
            'tone': S.string(
              enumValues: const ['neutral', 'accent', 'good', 'warn'],
            ),
          },
          required: const ['label', 'value'],
        ),
      ),
    },
    required: const ['items'],
  ),
  widgetBuilder: StatStrip.fromContext,
  exampleData: [
    () =>
        '''[{"id":"root","component":"StatStrip","items":[{"label":"Duration","value":"2h 30m","icon":"time","tone":"accent"},{"label":"Stops","value":"4","icon":"stops"},{"label":"Walk","value":"1.1 km","icon":"walk","tone":"good"}]}]''',
  ],
);

final CatalogItem quickBuilderCardItem = CatalogItem(
  name: 'QuickBuilderCard',
  dataSchema: S.object(
    description:
        'Interactive chip/slider preference builder that composes a custom '
        'request without an intermediate LLM round-trip.',
    properties: {
      'title': S.string(),
      'subtitle': S.string(),
      'submitLabel': S.string(),
      'promptTemplate': S.string(),
      'dataPath': S.string(),
      'groups': S.list(
        minItems: 1,
        maxItems: 4,
        items: S.object(
          properties: {
            'id': S.string(),
            'label': S.string(),
            'multiSelect': S.boolean(),
            'options': S.list(items: S.string(), minItems: 2, maxItems: 8),
          },
          required: const ['id', 'label', 'options'],
        ),
      ),
      'slider': S.object(
        properties: {
          'id': S.string(),
          'label': S.string(),
          'min': S.number(),
          'max': S.number(),
          'initial': S.number(),
          'unit': S.string(),
        },
        required: const ['id', 'label', 'min', 'max'],
      ),
    },
    required: const ['title', 'groups'],
  ),
  widgetBuilder: QuickBuilderCard.fromContext,
  exampleData: [
    () =>
        '''[{"id":"root","component":"QuickBuilderCard","title":"Dial in your afternoon","subtitle":"Pick a vibe and time budget.","submitLabel":"Build my plan","groups":[{"id":"vibe","label":"Vibe","multiSelect":true,"options":["Cozy cafes","Views","Hidden gems","Food crawl"]},{"id":"pace","label":"Pace","multiSelect":false,"options":["Low walking","Balanced","Adventure"]}],"slider":{"id":"hours","label":"Time available","min":1,"max":6,"initial":3,"unit":"hr"}}]''',
  ],
);

Widget _sparkBadge({double size = 28, double radius = 9}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: _C.accentSoft,
    borderRadius: .circular(radius),
  ),
  child: Center(child: exIc(PhosphorIconsFill.sparkle, size * 0.55, _C.accent)),
);

class SectionCard extends StatefulWidget {
  const SectionCard({
    required this.title,
    required this.children,
    this.subtitle,
    this.badge,
    this.tone = 'neutral',
    this.collapsible = false,
    this.initiallyExpanded = true,
    super.key,
  });

  factory SectionCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final childIds = j.stringList(m['children']).take(8);
    return SectionCard(
      title: j.string(m['title'], 'Section'),
      subtitle: j.nullableString(m['subtitle']),
      badge: j.nullableString(m['badge']),
      tone: j.string(m['tone'], 'neutral'),
      collapsible: j.boolean(m['collapsible'], fallback: false),
      initiallyExpanded:
          m['initiallyExpanded'] is! bool || m['initiallyExpanded']! as bool,
      children: [for (final id in childIds) ctx.buildChild(id)],
    );
  }

  final String title;
  final String? subtitle;
  final String? badge;
  final String tone;
  final bool collapsible;
  final bool initiallyExpanded;
  final List<Widget> children;

  @override
  State<SectionCard> createState() => _SectionCardState();
}

class _SectionCardState extends State<SectionCard> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  void didUpdateWidget(covariant SectionCard old) {
    super.didUpdateWidget(old);
    if (old.collapsible != widget.collapsible && !widget.collapsible) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final isAi = w.tone == 'ai';
    final isHighlight = w.tone == 'highlight';
    final accent = isAi ? _C.accent : (isHighlight ? _C.teal : _C.ink);
    final softBg = isAi
        ? _C.accentSoft
        : (isHighlight ? _C.tealSoft : _C.chipBg);
    final lead = isAi
        ? _sparkBadge(size: 26, radius: 8)
        : isHighlight
        ? exBox(
            exIc(PhosphorIconsRegular.stack, 15, _C.teal),
            _C.tealSoft,
            8,
            p: const .all(5),
          )
        : null;
    final bdg = w.badge == null
        ? null
        : ExplorePill(label: w.badge!, bg: softBg, fg: accent);
    final titleCol = exCol([
      exRowC([exE(Text(w.title, style: _T.display(size: 16.5))), ?bdg], 8),
      if (w.subtitle case final sub?) Text(sub, style: _T.muted),
    ], 2);
    final chevron = w.collapsible
        ? Icon(
            _expanded
                ? PhosphorIconsRegular.caretUp
                : PhosphorIconsRegular.caretDown,
            color: _C.muted,
            size: 18,
          )
        : null;
    final headerRow = exRowC([?lead, exE(titleCol), ?chevron], 10);
    final header = w.collapsible
        ? exTap(
            exPadE(const .symmetric(vertical: 2), headerRow),
            () => setState(() => _expanded = !_expanded),
            12,
          )
        : headerRow;

    final body = exColS([
      header,
      if (!w.collapsible || _expanded) ...[
        const Divider(height: 1, color: _C.hairline),
        exColS(w.children, 10),
      ],
    ], 11);
    return bayHopCard(radius: 18, padding: const .all(15), child: body);
  }
}

@immutable
class ComparisonOption {
  const ComparisonOption({
    required this.label,
    this.id,
    this.badge,
    this.highlight = false,
    this.query,
    this.actionName = 'open_experience',
  });

  factory ComparisonOption.fromJson(JsonMap m) => ComparisonOption(
    id: j.nullableString(m['id']),
    label: j.string(m['label'], 'Option'),
    badge: j.nullableString(m['badge']),
    highlight: j.boolean(m['highlight'], fallback: false),
    query: j.nullableString(m['query']),
    actionName: j.string(m['actionName'], 'open_experience'),
  );

  final String? id;
  final String label;
  final String? badge;
  final bool highlight;
  final String? query;
  final String actionName;
}

@immutable
class ComparisonRowData {
  const ComparisonRowData({required this.label, required this.values});

  factory ComparisonRowData.fromJson(JsonMap m) => ComparisonRowData(
    label: j.string(m['label'], 'Criteria'),
    values: j.stringList(m['values']).take(4).toList(),
  );

  final String label;
  final List<String> values;
}

class ComparisonMatrix extends StatelessWidget {
  const ComparisonMatrix({
    required this.title,
    required this.options,
    required this.rows,
    required this.onAction,
    this.subtitle,
    this.recommendation,
    super.key,
  });

  factory ComparisonMatrix.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return ComparisonMatrix(
      title: j.string(m['title'], 'Compare options'),
      subtitle: j.nullableString(m['subtitle']),
      recommendation: j.nullableString(m['recommendation']),
      options: [
        for (final o in j.mapList(m['options']).take(4))
          ComparisonOption.fromJson(o),
      ],
      rows: [
        for (final r in j.mapList(m['rows']).take(6))
          ComparisonRowData.fromJson(r),
      ],
      onAction: exploreActionDispatcher(ctx),
    );
  }

  final String title;
  final String? subtitle;
  final String? recommendation;
  final List<ComparisonOption> options;
  final List<ComparisonRowData> rows;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    final n = options.length;
    if (n == 0) return const SizedBox.shrink();

    Widget headerCell(ComparisonOption opt) {
      final hi = opt.highlight;
      final bg = hi ? _C.accentSoft : _C.surfaceSubtle;
      final bd = hi ? _C.accent.withValues(alpha: 0.35) : _C.hairline;
      final fg = hi ? _C.accent : _C.ink;
      return exBox(
        exCol([
          Text(opt.label, style: exSt(13, fg, .w700, 1.15), maxLines: 2),
          if (opt.badge case final b?)
            ExplorePill(
              label: b,
              bg: hi ? _C.accent : _C.surface,
              fg: hi ? Colors.white : _C.ink2,
              fontSize: 10.5,
              padding: exHv(8, 3),
            ),
        ], 5),
        bg,
        12,
        p: const .all(9),
        b: bd,
      );
    }

    Widget rowWidget(ComparisonRowData row, int idx) {
      final bg = idx.isEven ? _C.surfaceSubtle : Colors.transparent;
      return exBox(
        exCol([
          Text(row.label.toUpperCase(), style: _T.label),
          Row(
            crossAxisAlignment: .start,
            spacing: 8,
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Text(
                    i < row.values.length ? row.values[i] : '—',
                    style: exSt(
                      12.5,
                      options[i].highlight ? _C.ink : _C.ink2,
                      options[i].highlight ? .w600 : .w500,
                      1.3,
                    ),
                  ),
                ),
            ],
          ),
        ], 4),
        bg,
        10,
        p: exHv(10, 8),
      );
    }

    final pickButtons = [
      for (final opt in options)
        if (opt.query case final q? when q.isNotEmpty)
          exChip(
            'Pick ${opt.label}',
            () => onAction(opt.actionName, {
              'label': opt.label,
              'query': q,
              'title': opt.label,
              if (opt.id != null) 'id': opt.id,
            }),
            ic: opt.highlight
                ? PhosphorIconsFill.sparkle
                : PhosphorIconsRegular.arrowRight,
            bg: opt.highlight ? _C.accentSoft : null,
            st: exSt(12.5, opt.highlight ? _C.accent : _C.ink, .w700),
          ),
    ];

    final table = exColS([
      Row(
        crossAxisAlignment: .start,
        spacing: 8,
        children: [for (final opt in options) Expanded(child: headerCell(opt))],
      ),
      for (final (idx, row) in rows.indexed) rowWidget(row, idx),
    ], 6);

    final kids = <Widget>[
      exRowC([
        exIc(PhosphorIconsRegular.scales, 19, _C.accent),
        exE(Text(title, style: _T.display(size: 16.5))),
      ], 8),
      if (subtitle case final sub?) Text(sub, style: _T.muted),
      if (n > 2)
        SingleChildScrollView(
          scrollDirection: .horizontal,
          child: SizedBox(width: n * 136.0, child: table),
        )
      else
        table,
      if (recommendation case final rec?)
        bayHopNoteBanner(rec, padding: const .all(10)),
      if (pickButtons.isNotEmpty) exWrap(pickButtons, 8),
    ];

    return bayHopCard(
      radius: 18,
      padding: const .all(15),
      child: exColS(kids, 10),
    );
  }
}

@immutable
class StatStripItemData {
  const StatStripItemData({
    required this.label,
    required this.value,
    this.icon,
    this.tone = 'neutral',
  });

  factory StatStripItemData.fromJson(JsonMap m) => StatStripItemData(
    label: j.string(m['label'], 'Metric'),
    value: j.string(m['value'], '—'),
    icon: j.nullableString(m['icon']),
    tone: j.string(m['tone'], 'neutral'),
  );

  final String label;
  final String value;
  final String? icon;
  final String tone;
}

class StatStrip extends StatelessWidget {
  const StatStrip({required this.items, this.title, super.key});

  factory StatStrip.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return StatStrip(
      title: j.nullableString(m['title']),
      items: [
        for (final it in j.mapList(m['items']).take(4))
          StatStripItemData.fromJson(it),
      ],
    );
  }

  final String? title;
  final List<StatStripItemData> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    Widget tile(StatStripItemData item) {
      final (fg, bg) = switch (item.tone) {
        'accent' => (_C.accent, _C.accentSoft),
        'good' => (_C.good, _C.good.withValues(alpha: 0.11)),
        'warn' => (_C.warnText, _C.warnSurface),
        _ => (_C.ink, _C.surfaceSubtle),
      };
      final ic = item.icon == null ? null : _statIcon(item.icon!);
      return exBox(
        exCol([
          exRowC([
            if (ic != null) exIc(ic, 14, fg),
            Flexible(
              child: Text(
                item.label.toUpperCase(),
                maxLines: 1,
                overflow: .ellipsis,
                style: _T.label.copyWith(color: _C.muted),
              ),
            ),
          ], 4),
          Text(
            item.value,
            maxLines: 1,
            overflow: .ellipsis,
            style: _T.mono(size: 15, weight: .w700, color: fg),
          ),
        ], 4),
        bg,
        14,
        p: exHv(12, 10),
        b: _C.hairline,
      );
    }

    final row = LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : 340.0;
        final cols = items.length <= 2
            ? items.length
            : (w < 340 ? 2 : items.length);
        final tileW = (w - (cols - 1) * 8) / cols;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final it in items) SizedBox(width: tileW, child: tile(it)),
          ],
        );
      },
    );
    if (title == null) return row;
    return exColS([Text(title!, style: _T.label), row], 6);
  }

  static IconData _statIcon(String name) => switch (name) {
    'time' => PhosphorIconsRegular.clock,
    'walk' => PhosphorIconsRegular.personSimpleWalk,
    'money' => PhosphorIconsRegular.currencyDollar,
    'transit' => PhosphorIconsRegular.trainSimple,
    'weather' => PhosphorIconsRegular.sun,
    'stops' => PhosphorIconsRegular.mapPin,
    'spark' => PhosphorIconsFill.sparkle,
    'star' => PhosphorIconsFill.star,
    _ => PhosphorIconsRegular.chartBar,
  };
}

@immutable
class QuickBuilderGroup {
  const QuickBuilderGroup({
    required this.id,
    required this.label,
    required this.options,
    this.multiSelect = false,
  });

  factory QuickBuilderGroup.fromJson(JsonMap m) => QuickBuilderGroup(
    id: j.string(m['id'], 'group'),
    label: j.string(m['label'], 'Options'),
    multiSelect: j.boolean(m['multiSelect'], fallback: false),
    options: j.stringList(m['options']).take(8).toList(),
  );

  final String id;
  final String label;
  final bool multiSelect;
  final List<String> options;
}

@immutable
class QuickBuilderSlider {
  const QuickBuilderSlider({
    required this.id,
    required this.label,
    required this.min,
    required this.max,
    this.initial,
    this.unit,
  });

  factory QuickBuilderSlider.fromJson(JsonMap m) {
    final min = j.nullableDouble(m['min']) ?? 1;
    final rawMax = j.nullableDouble(m['max']) ?? (min + 4);
    final max = rawMax > min ? rawMax : min + 1;
    final init = j.nullableDouble(m['initial']);
    return QuickBuilderSlider(
      id: j.string(m['id'], 'range'),
      label: j.string(m['label'], 'Target'),
      min: min,
      max: max,
      initial: init?.clamp(min, max),
      unit: j.nullableString(m['unit']),
    );
  }

  final String id;
  final String label;
  final double min;
  final double max;
  final double? initial;
  final String? unit;
}

class QuickBuilderCard extends StatefulWidget {
  const QuickBuilderCard({
    required this.title,
    required this.groups,
    required this.onAction,
    this.subtitle,
    this.submitLabel = 'Build my plan',
    this.promptTemplate,
    this.slider,
    this.dataContext,
    this.dataPath,
    super.key,
  });

  factory QuickBuilderCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final rawSlider = m['slider'];
    return QuickBuilderCard(
      title: j.string(m['title'], 'Customize your plan'),
      subtitle: j.nullableString(m['subtitle']),
      submitLabel: j.string(m['submitLabel'], 'Build my plan'),
      promptTemplate: j.nullableString(m['promptTemplate']),
      dataPath: j.nullableString(m['dataPath']),
      dataContext: ctx.dataContext,
      groups: [
        for (final g in j.mapList(m['groups']).take(4))
          QuickBuilderGroup.fromJson(g),
      ],
      slider: rawSlider is Map
          ? QuickBuilderSlider.fromJson(j.map(rawSlider))
          : null,
      onAction: exploreActionDispatcher(ctx),
    );
  }

  final String title;
  final String? subtitle;
  final String submitLabel;
  final String? promptTemplate;
  final List<QuickBuilderGroup> groups;
  final QuickBuilderSlider? slider;
  final DataContext? dataContext;
  final String? dataPath;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<QuickBuilderCard> createState() => _QuickBuilderCardState();
}

class _QuickBuilderCardState extends State<QuickBuilderCard> {
  final Map<String, Set<String>> _selected = {};
  double? _sliderValue;

  @override
  void initState() {
    super.initState();
    _initDefaults();
  }

  void _initDefaults() {
    for (final g in widget.groups) {
      if (!g.multiSelect && g.options.isNotEmpty) {
        _selected[g.id] = {g.options.first};
      } else {
        _selected[g.id] = {};
      }
    }
    final s = widget.slider;
    if (s != null) {
      _sliderValue = s.initial ?? ((s.min + s.max) / 2);
    }
    _syncDataModel();
  }

  void _syncDataModel() {
    final dc = widget.dataContext;
    final path = widget.dataPath;
    if (dc == null || path == null || path.trim().isEmpty) return;
    final payload = <String, Object?>{
      for (final g in widget.groups)
        g.id: (_selected[g.id] ?? const <String>{}).toList(),
      if (widget.slider != null && _sliderValue != null)
        widget.slider!.id: _sliderValue,
    };
    try {
      dc.update(DataPath(path), payload);
    } on Object {
      // Ignore invalid model paths cleanly.
    }
  }

  void _toggle(QuickBuilderGroup g, String option) {
    setState(() {
      final set = _selected.putIfAbsent(g.id, () => <String>{});
      if (g.multiSelect) {
        if (!set.remove(option)) set.add(option);
      } else {
        set
          ..clear()
          ..add(option);
      }
    });
    _syncDataModel();
  }

  void _submit() {
    final parts = <String>[];
    final selections = <String, Object?>{};
    for (final g in widget.groups) {
      final picked = (_selected[g.id] ?? const <String>{}).toList();
      if (picked.isNotEmpty) {
        selections[g.id] = g.multiSelect ? picked : picked.first;
        parts.add('${g.label}: ${picked.join(', ')}');
      }
    }
    final s = widget.slider;
    if (s != null && _sliderValue != null) {
      final v = _formatSlider(_sliderValue!, s.unit);
      selections[s.id] = _sliderValue;
      parts.add('${s.label}: $v');
    }
    final summary = parts.isEmpty ? 'Surprise me' : parts.join('; ');
    final query = widget.promptTemplate != null
        ? '${widget.promptTemplate} ($summary)'
        : 'Build a personalized plan matching these picks: $summary.';
    widget.onAction('build_custom_plan', {
      'title': widget.title,
      'query': query,
      'selections': selections,
    });
  }

  static String _formatSlider(double value, String? unit) {
    final isWhole = (value - value.roundToDouble()).abs() < 0.05;
    final numStr = isWhole ? '${value.round()}' : value.toStringAsFixed(1);
    return unit == null || unit.isEmpty ? numStr : '$numStr $unit';
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final s = w.slider;
    final kids = <Widget>[
      exRowC([
        _sparkBadge(),
        exE(Text(w.title, style: _T.display(size: 17))),
      ], 10),
      if (w.subtitle case final sub?) Text(sub, style: _T.muted),
      for (final g in w.groups)
        exCol([
          Text(g.label.toUpperCase(), style: _T.label),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final opt in g.options)
                FilterChip(
                  label: Text(opt),
                  selected: (_selected[g.id] ?? const {}).contains(opt),
                  selectedColor: _C.accentSoft,
                  checkmarkColor: _C.accent,
                  labelStyle: exSt(
                    12.5,
                    (_selected[g.id] ?? const {}).contains(opt)
                        ? _C.accent
                        : _C.ink,
                    .w600,
                  ),
                  visualDensity: .compact,
                  onSelected: (_) => _toggle(g, opt),
                ),
            ],
          ),
        ], 6),
      if (s != null && _sliderValue != null)
        exCol([
          exRowC([
            Text(s.label.toUpperCase(), style: _T.label),
            const Spacer(),
            Text(
              _formatSlider(_sliderValue!, s.unit),
              style: _T.mono(size: 13, weight: .w700, color: _C.accent),
            ),
          ]),
          Slider(
            value: _sliderValue!.clamp(s.min, s.max),
            min: s.min,
            max: s.max,
            divisions: (s.max - s.min) >= 1 && (s.max - s.min) <= 20
                ? (s.max - s.min).round()
                : null,
            activeColor: _C.accent,
            onChanged: (v) {
              setState(() => _sliderValue = v);
              _syncDataModel();
            },
          ),
        ], 2),
      exBtn(w.submitLabel, PhosphorIconsFill.sparkle, _submit),
    ];
    return bayHopCard(
      radius: 18,
      padding: const .all(15),
      child: exColS(kids, 11),
    );
  }
}
