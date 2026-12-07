import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/util/json.dart' as jv;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

export 'package:bayhop/transit/live_departures_board.dart';
export 'package:bayhop/transit/transit_models.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const _topHair = BoxDecoration(
  border: Border(top: BorderSide(color: _C.hairline)),
);
const _noTime =
    'Transit timing is unavailable for this route. Check route '
    'planner setup or choose stops with mapped coordinates.';

enum TransitRouteMode { transit, walk, drive }

class TransitRouteSelection {
  const TransitRouteSelection({
    required this.journey,
    this.mode = .transit,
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
    this.onRouteCleared,
    super.key,
  });
  final ValueChanged<TransitRouteSelection> onRouteSelected;
  final VoidCallback? onRouteCleared;
  static TransitRouteSelectionScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TransitRouteSelectionScope>();
  void selectJourney(TransitJourney j) => onRouteSelected(.new(journey: j));
  void selectRoute(TransitRouteSelection s) => onRouteSelected(s);
  void clearRoute() => onRouteCleared?.call();
  @override
  bool updateShouldNotify(TransitRouteSelectionScope old) =>
      old.onRouteSelected != onRouteSelected ||
      old.onRouteCleared != onRouteCleared;
}

Widget _tx(String s, double z, [Color c = _C.ink, FontWeight w = .w600]) =>
    Text(s, style: exSt(z, c, w));
Widget _mt(String s, double z, [Color c = _C.ink, FontWeight w = .w700]) =>
    Text(
      s,
      style: _T.mono(size: z, color: c, weight: w),
    );

Widget _rm(List<Widget> k, [double s = 0]) =>
    Row(mainAxisSize: .min, spacing: s, children: k);
Widget _cm(List<Widget> k, [CrossAxisAlignment a = .start, double s = 2]) =>
    Column(mainAxisSize: .min, crossAxisAlignment: a, spacing: s, children: k);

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
  factory TransitExploreBranch.fromContext(CatalogItemContext ctx) {
    final j = jv.map(ctx.data);
    return .new(
      title: jv.string(j['title'], 'Explore nearby'),
      subtitle: jv.string(j['subtitle']),
      badge: jv.nullableString(j['badge']),
      destination: jv.nullableString(j['destination']),
      query: jv.string(j['query']),
      actionName: jv.string(j['actionName'], 'open_explore'),
      onAction: exploreActionDispatcher(ctx),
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
    final ic = exIc(PhosphorIconsRegular.compass, 20, _C.ink);
    final lead = Container(
      width: 38,
      height: 38,
      decoration: bayHopSquircleDecoration(
        color: _C.surfaceSubtle,
        radius: 11,
        borderColor: _C.hairline,
      ),
      child: ic,
    );
    final b = badge == null ? null : BayHopChip(label: badge!);
    final top = exRowC([exE(exTxt(title, _T.bold15)), ?b], 8);
    final sub = subtitle.isEmpty ? null : exTxt(subtitle, _T.muted, 2);
    const chev = Icon(
      PhosphorIconsRegular.caretRight,
      size: 16,
      color: _C.faint,
    );
    final row = exRowC([
      lead,
      exE(exCol([top, ?sub], 3)),
      chev,
    ], 12);
    final data = {'title': title, 'query': query, 'destination': ?destination};
    final card = bayHopCard(padding: const .all(14), child: row);
    return exTap(card, () => onAction(actionName, data), 16);
  }
}

class SuggestedFollowUp {
  const SuggestedFollowUp({required this.label, required this.query});
  factory SuggestedFollowUp.fromJson(JsonMap j) =>
      .new(label: jv.string(j['label']), query: jv.string(j['query']));
  final String label;
  final String query;
}

class SuggestedFollowUps extends StatelessWidget {
  const SuggestedFollowUps({
    required this.suggestions,
    required this.onAction,
    super.key,
  });
  factory SuggestedFollowUps.fromContext(CatalogItemContext ctx) {
    final r = jv.mapList(jv.map(ctx.data)['suggestions']).take(4);
    final list = [for (final x in r) SuggestedFollowUp.fromJson(x)];
    return .new(suggestions: list, onAction: exploreActionDispatcher(ctx));
  }
  final List<SuggestedFollowUp> suggestions;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    final st = exSt(12.5, _C.ink, .w600);
    Widget chip(SuggestedFollowUp s) => ActionChip(
      avatar: const Icon(
        PhosphorIconsRegular.arrowUpRight,
        size: 14,
        color: _C.muted,
      ),
      label: Text(s.label),
      labelStyle: st,
      visualDensity: .compact,
      onPressed: () =>
          onAction('follow_up', {'query': s.query, 'label': s.label}),
    );
    final row = exRowC([for (final s in suggestions) chip(s)], 8);
    final sc = SingleChildScrollView(scrollDirection: .horizontal, child: row);
    return BayHopEdgeFadeChipStrip(child: SizedBox(height: 38, child: sc));
  }
}

abstract final class TransitPlaceSearch {
  static Widget fromContext(CatalogItemContext context) =>
      ExplorePlaceSearch.fromContext(context);
}

class TransitJourneyCard extends StatefulWidget {
  const TransitJourneyCard({required this.journey, super.key});
  factory TransitJourneyCard.fromJson(Map<String, Object?> json) =>
      .new(journey: .fromJson(json));
  final TransitJourney journey;
  @override
  State<TransitJourneyCard> createState() => _TransitJourneyCardState();
}

class _TransitJourneyCardState extends State<TransitJourneyCard> {
  late bool _open = widget.journey.recommended;
  String? _lastKey;
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant TransitJourneyCard old) {
    super.didUpdateWidget(old);
    final k = transitJourneyStateKey(widget.journey);
    if (transitJourneyStateKey(old.journey) == k) return;
    _open = widget.journey.recommended;
    _sync();
  }

  void _sync() {
    final j = widget.journey;
    final k = transitJourneyStateKey(j);
    if (!j.recommended || !j.hasUsableTiming || _lastKey == k) return;
    _lastKey = k;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      TransitRouteSelectionScope.maybeOf(context)?.selectJourney(j);
    });
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.journey;
    const e = TransitNoteCard(tone: .warning, text: _noTime);
    if (!j.hasUsableTiming) return e;
    final (tl, fl) = (j.timeline, j.fareLabel);
    final b = j.recommended ? 'Recommended' : (j.tag.isEmpty ? 'Route' : j.tag);
    final pill = TransitBadgePill(label: b, recommended: j.recommended);
    final fare = fl.isEmpty ? null : _mt(fl, 14, _C.ink, .w600);
    final hdr = exRowC([pill, const Spacer(), ?fare]);
    final watch = _watchBtn(JourneyWatchScope.maybeOf(context), j);
    final hero = TransitJourneyHero(journey: j, arrive: tl.arrive);
    final chips = TransitLegChips(legs: j.legs);
    final steps = _open ? TransitJourneySteps(timeline: tl) : null;
    final th = TransitStepsToggleHint(open: _open);
    const pad = EdgeInsets.fromLTRB(16, 16, 16, 15);
    final kids = [hdr, hero, chips, ?watch, ?steps, th];
    final card = bayHopCard(padding: pad, child: exCol(kids, 12));
    return exTap(card, () {
      TransitRouteSelectionScope.maybeOf(context)?.selectJourney(j);
      setState(() => _open = !_open);
    }, 16);
  }

  Widget? _watchBtn(JourneyWatchController? wc, TransitJourney j) {
    final tgt = wc == null
        ? null
        : resolveJourneyWatchTarget(j, now: () => wc.currentTime);
    if (wc == null || tgt == null) return null;
    final lb = ListenableBuilder(
      listenable: wc,
      builder: (ctx, _) {
        final on = wc.activeTarget?.sameJourneyAs(tgt) ?? false;
        final (ic, s) = on
            ? (PhosphorIconsFill.bellRinging, 'Watching')
            : (PhosphorIconsRegular.bell, 'Watch');
        final fg = on ? _C.accent : _C.muted;
        final row = _rm([exIc(ic, 15, fg), _tx(s, 12.5, fg)], 5);
        Future<void> tap() async {
          if (on) return wc.stopWatching();
          if (!await wc.startWatching(tgt) && ctx.mounted) {
            const bar = SnackBar(content: Text("Can't watch this trip live"));
            ScaffoldMessenger.of(ctx).showSnackBar(bar);
          }
        }

        return exTap(exPadE(exHv(8, 5), row), tap, 10);
      },
    );
    return Align(alignment: .centerRight, child: lb);
  }
}

class TransitJourneyHero extends StatelessWidget {
  factory TransitJourneyHero({
    required TransitJourney journey,
    required String arrive,
    Key? key,
  }) {
    final c = journey.changes;
    return .summary(
      key: key,
      duration: journey.duration,
      depart: journey.depart,
      arrive: arrive,
      rightTitle: c == 0 ? 'Direct' : '$c change${c == 1 ? '' : 's'}',
      rightSubtitle: journey.crowd,
    );
  }
  const TransitJourneyHero.summary({
    required this.duration,
    required this.depart,
    required this.arrive,
    this.rightTitle,
    this.rightSubtitle,
    super.key,
  });
  final int duration;
  final String depart;
  final String arrive;
  final String? rightTitle;
  final String? rightSubtitle;
  @override
  Widget build(BuildContext context) {
    final (ttl, sub) = (rightTitle ?? '', rightSubtitle ?? '');
    final big = _T.display(size: 48, height: 0.85, letterSpacing: -1.5);
    final tm = Text('$depart → $arrive', style: _T.mono());
    final mid = exPadE(const .only(bottom: 5), _cm([_tx('min', 13), tm]));
    final tW = ttl.isEmpty ? null : _tx(ttl, 12.5, _C.ink2);
    final sW = sub.isEmpty ? null : Text(sub, style: _T.faint);
    final end = tW == null && sW == null
        ? null
        : exPadE(const .only(bottom: 3), _cm([?tW, ?sW], .end));
    final n = Text('$duration', style: big);
    final k = [n, const SizedBox(width: 11), mid, const Spacer(), ?end];
    return Row(crossAxisAlignment: .end, children: k);
  }
}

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
    final star = recommended
        ? exIc(PhosphorIconsFill.star, 11, _C.accent)
        : null;
    final bg = recommended ? _C.ink : _C.chipBg;
    final fg = recommended ? _w : _C.ink2;
    final r = _rm([?star, _tx(label, 11.5, fg)], 5);
    return Container(
      padding: exHv(9, 4),
      decoration: bayHopSquircleDecoration(color: bg, radius: 8),
      child: r,
    );
  }
}

class TransitStepsToggleHint extends StatelessWidget {
  const TransitStepsToggleHint({required this.open, super.key});
  final bool open;
  @override
  Widget build(BuildContext context) {
    final c = open ? _C.muted : _C.teal;
    final ic = open
        ? PhosphorIconsRegular.caretUp
        : PhosphorIconsRegular.caretDown;
    final t = _tx(open ? 'Hide steps' : 'Step-by-step', 12.5, c);
    final k = [t, exIc(ic, 14, c)];
    return Row(mainAxisAlignment: .center, spacing: 5, children: k);
  }
}

class TransitJourneySteps extends StatelessWidget {
  const TransitJourneySteps({required this.timeline, super.key});
  final TransitTimeline timeline;
  @override
  Widget build(BuildContext context) {
    final s = timeline.steps;
    final last = s.length - 1;
    final c = exCol([for (var i = 0; i <= last; i++) _step(s[i], i, last)]);
    const p = EdgeInsets.only(top: 14);
    return Container(padding: p, decoration: _topHair, child: c);
  }

  Widget _step(TransitTimelineStep s, int idx, int last) {
    final (l, st) = (s.resolvedLine, s.stops);
    final op = '${l.operatorName} ${l.label}'.trim();
    final rideD = '$op · ${st == null ? '' : '$st stops · '}${s.minutes} min';
    final (ttl, dtl) = switch (s.kind) {
      .origin => ('Depart ${s.station}', ''),
      .destination => ('Arrive ${s.station}', ''),
      .ride => ('Ride to ${s.to}', rideD),
      .change => ('Change at ${s.station}', '${s.minutes} min'),
      .walk => ('Walk to ${s.to}', '${s.minutes} min'),
    };
    final tm = s.kind == .ride ? '${s.minutes} min' : s.time;
    final tSt = _T.mono(size: 11, color: const Color(0xFF59626A));
    final lt = Text(tm, textAlign: .right, style: tSt);
    final left = SizedBox(width: 42, child: exPadE(const .only(top: 1), lt));
    final p = _RailPainter(l.color, s.kind, idx, last);
    final rail = SizedBox(width: 16, child: CustomPaint(painter: p));
    final sub = dtl.isEmpty ? null : Text(dtl, style: _T.muted);
    final col = exCol([_tx(ttl, 14), ?sub], 2);
    final right = exE(exPadE(const .only(bottom: 15), col));
    return IntrinsicHeight(child: exRowS([left, rail, right], 11));
  }
}

class _RailPainter extends CustomPainter {
  const _RailPainter(this.color, this.kind, this.idx, this.last);
  final Color color;
  final TransitTimelineStepKind kind;
  final int idx;
  final int last;
  @override
  void paint(Canvas canvas, Size size) {
    const ny = 9.0;
    const g = Color(0xFFC6CDD2);
    final (rail, dash, r, bdr) = switch (kind) {
      .ride => (color, false, 0.0, Colors.transparent),
      .change => (g, true, 7.0, const Color(0xFF2A3036)),
      .walk => (g, true, 5.5, const Color(0xFFAAB2B8)),
      _ => (color, false, 7.0, color),
    };
    final cx = size.width / 2;
    final (top, bot) = (idx == 0 ? ny : 0.0, idx == last ? ny : size.height);
    final p = Paint()
      ..color = rail
      ..strokeWidth = 3
      ..strokeCap = .round;
    void ln(double a, double b) =>
        canvas.drawLine(Offset(cx, a), Offset(cx, b), p);
    if (dash) {
      for (var y = top; y < bot; y += 10) {
        ln(y, y + 5 > bot ? bot : y + 5);
      }
    } else {
      ln(top, bot);
    }
    if (r <= 0) return;
    final st = Paint()
      ..color = bdr
      ..style = .stroke
      ..strokeWidth = 3;
    final c0 = Offset(cx, ny);
    canvas
      ..drawCircle(c0, r, Paint()..color = _C.surface)
      ..drawCircle(c0, r - 1.5, st);
  }

  @override
  bool shouldRepaint(_RailPainter o) =>
      o.color != color || o.kind != kind || o.idx != idx || o.last != last;
}

class TransitLegChips extends StatelessWidget {
  const TransitLegChips({required this.legs, super.key});
  final List<TransitLeg> legs;
  @override
  Widget build(BuildContext context) {
    const arr = Icon(
      PhosphorIconsRegular.arrowRight,
      size: 12,
      color: _C.faint,
    );
    Widget chip(TransitLeg leg) {
      if (leg.type == .change) return arr;
      if (leg.type == .walk) {
        final w = exIc(PhosphorIconsRegular.personSimpleWalk, 13, _C.muted);
        final t = _tx('${leg.minutes} min', 11.5, _C.muted);
        return exBox(_rm([w, t], 3), _C.chipBg, 8, p: exHv(8, 5));
      }
      final l = leg.resolvedLine;
      final n = _shortLineName(l);
      final same = n.toLowerCase().startsWith(l.operatorName.toLowerCase());
      final t = same ? n : '${l.operatorName} $n'.trim();
      final lbl = leg.minutes > 0 ? '$t · ${leg.minutes}m' : t;
      final tx = _tx(lbl, 11.5, l.textColor, .w700);
      return exBox(tx, l.color, 8, p: exHv(8, 5));
    }

    final k = [for (final l in legs) chip(l)];
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: .center,
      children: k,
    );
  }
}

class TransitDeparturesCard extends StatelessWidget {
  const TransitDeparturesCard({
    required this.station,
    required this.departures,
    this.live = false,
    this.statusLabel,
    super.key,
  });
  factory TransitDeparturesCard.fromJson(Map<String, Object?> j) => .new(
    station: jv.string(j['station'], 'Station'),
    live: jv.boolean(j['live'], fallback: false),
    statusLabel: jv.nullableString(j['statusLabel']),
    departures: [for (final d in jv.mapList(j['list'])) .fromJson(d)],
  );
  factory TransitDeparturesCard.fromBartBoard(
    LiveDepartureBoard b, {
    String? statusLabel,
  }) => .new(
    station: b.station,
    live: b.live,
    statusLabel: statusLabel ?? b.statusLabel,
    departures: b.departures,
  );
  final String station;
  final List<TransitDeparture> departures;
  final bool live;
  final String? statusLabel;
  @override
  Widget build(BuildContext context) {
    final st = _tx(statusLabel ?? 'Planned', 11.5, _C.muted, .w700);
    final pill = live && statusLabel == null
        ? const TransitLivePill()
        : exBox(st, _C.chipBg, 999, p: exHv(10, 5));
    final sT = Text(station, style: _T.display(size: 23));
    final uT = Text('Upcoming departures', style: _T.muted);
    final p4 = exPadE(const .only(top: 4), pill);
    final left = exE(exCol([sT, uT], 2));
    final hdr = exRow([left, p4], 12);
    final list = exCol([for (final d in departures) _depRow(d)]);
    final c = bayHopCard(padding: .zero, clip: true, child: list);
    return exCol([hdr, c], 12);
  }

  Widget _depRow(TransitDeparture d) {
    final l = d.resolvedLine;
    final sub = _departureSubline(d, l);
    final dW = exTxt(d.destination, _T.body(weight: .w600));
    final sW = sub.isEmpty ? null : exTxt(sub, _T.faint);
    final bul = BayHopLineBullet(label: _shortLineName(l), color: l.color);
    final mid = exE(exCol([dW, ?sW], 1));
    final row = exRowC([bul, mid, _eta(d)], 12);
    return Container(padding: exHv(14, 13), decoration: _topHair, child: row);
  }

  Widget _eta(TransitDeparture d) {
    final (st, kind) = (d.serviceTime, d.serviceTimeKind?.trim().toLowerCase());
    if (st != null && kind != 'relativedepartureminutes') {
      final loc = st.toLocal();
      final h = loc.hour % 12 == 0 ? 12 : loc.hour % 12;
      final m = loc.minute.toString().padLeft(2, '0');
      final clk = '$h:$m ${loc.hour < 12 ? 'AM' : 'PM'}';
      final lbl = d.timeStatusLabel?.trim() ?? '';
      final sub = lbl.isEmpty ? d.etaLabel : '$lbl - ${d.etaLabel}';
      return _cm([_mt(clk, 18), Text(sub, style: _T.faint)], .end, 1);
    }
    if (d.minutes <= 0) return _mt('Now', 18, _C.accent);
    final k = [_mt('${d.minutes}', 25), Text('min', style: _T.faint)];
    return Row(
      mainAxisSize: .min,
      crossAxisAlignment: .baseline,
      textBaseline: .alphabetic,
      spacing: 3,
      children: k,
    );
  }
}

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
  factory TransitAlertCard.fromJson(Map<String, Object?> j) => .new(
    line: jv.string(j['line'], 'bart-yellow'),
    status: jv.string(j['status'], 'good'),
    detail: jv.string(j['detail']),
    updated: jv.nullableString(j['updated']),
    lineColor: jv.string(j['lineColor']),
    lineLabel: jv.string(j['lineLabel']),
  );
  final String line;
  final String status;
  final String detail;
  final String? updated;
  final String lineColor;
  final String lineLabel;
  @override
  Widget build(BuildContext context) {
    final tl = resolvedLineFor(id: line, colorHex: lineColor, label: lineLabel);
    final (lbl, dot, txt) = switch (status) {
      'major' => ('Major disruption', _C.severe, _C.severeText),
      'minor' => ('Minor delays', _C.warn, _C.warnText),
      _ => ('Good service', _C.good, _C.good),
    };
    final lTx = _tx(tl.label, 12, _C.contrastOn(tl.color), .w700);
    final tag = exBox(lTx, tl.color, 8, p: exHv(11, 5));
    final dotW = exSq(9, ColoredBox(color: dot), 9);
    final stRow = _rm([dotW, Flexible(child: _tx(lbl, 15, txt, .w700))], 7);
    final dW = detail.isEmpty ? null : Text(detail, style: _T.ink2);
    final u = updated ?? '';
    const ud = TransitStatusDot(color: _C.live);
    final uRow = u.isEmpty
        ? null
        : exRowC([ud, _mt('Updated $u', 11, _C.faint, .w500)], 7);
    final hdr = exRowC([tag, Flexible(child: stRow)], 10);
    final body = exCol([hdr, ?dW, ?uRow], 13);
    return bayHopCard(child: body);
  }
}

enum TransitNoteTone { neutral, warning }

class TransitNoteCard extends StatelessWidget {
  const TransitNoteCard({
    required this.text,
    this.tone = .neutral,
    this.maxLines,
    super.key,
  });
  factory TransitNoteCard.fromJson(Map<String, Object?> j) => .new(
    text: jv.string(j['text']),
    tone: jv.string(j['tone']) == 'warning' ? .warning : .neutral,
  );
  final String text;
  final TransitNoteTone tone;
  final int? maxLines;
  @override
  Widget build(BuildContext context) => bayHopNoteBanner(
    text,
    warning: tone == .warning,
    maxLines: maxLines,
    padding: const .all(14),
  );
}

class TransitLivePill extends StatelessWidget {
  const TransitLivePill({super.key});
  @override
  Widget build(BuildContext context) {
    const d = TransitStatusDot(color: _C.live);
    return _rm([d, _tx('LIVE', 11, _C.live, .w700)], 6);
  }
}

class TransitStatusDot extends StatelessWidget {
  const TransitStatusDot({required this.color, super.key});
  final Color color;
  @override
  Widget build(BuildContext context) {
    final g = BoxShadow(color: color.withValues(alpha: 0.18), spreadRadius: 3);
    final d = BoxDecoration(color: color, shape: .circle, boxShadow: [g]);
    return Container(width: 8, height: 8, decoration: d);
  }
}

String _shortLineName(TransitLine l) => l.label.endsWith(' Line')
    ? l.label.substring(0, l.label.length - 5)
    : l.label;

String _departureSubline(TransitDeparture d, TransitLine l) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in [
    d.lineLabel ?? l.label,
    d.operatorName ?? l.operatorName,
    d.mode,
    if (d.platform != null) 'Plat ${d.platform}',
  ]) {
    final t = raw?.trim();
    if (t != null && t.isNotEmpty && seen.add(t.toLowerCase())) out.add(t);
  }
  return out.join(' - ');
}
