import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:bayhop/util/json.dart' as jv;
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
typedef _M = TransitRouteMode;
typedef _Opt = TransitModeOption;
typedef _Seg = TransitItinerarySegment;
typedef _Sel = TransitRouteSelection;
typedef _Hero = TransitJourneyHero;
const _d180 = Duration(milliseconds: 180);
const _jk = ['from', 'to', 'depart', 'arrive', 'duration', 'legs'];
const _eMsg = 'Add stops to your itinerary to plan a multi-leg trip.';

Widget _tap(VoidCallback f, Widget c, [Key? k]) =>
    GestureDetector(key: k, behavior: .opaque, onTap: f, child: c);

class TransitModeOption {
  const TransitModeOption({
    required this.minutes,
    required this.distanceMeters,
    required this.depart,
    required this.arrive,
  });
  static TransitModeOption? fromJson(Object? json) {
    if (json is! Map) return null;
    final v = jv.map(json);
    final m = jv.integer(v['mins']);
    if (m <= 0) return null;
    String s(String k) => jv.string(v[k], '--:--');
    final dm = jv.integer(v['distanceMeters']);
    final (d, a) = (s('depart'), s('arrive'));
    return _Opt(minutes: m, distanceMeters: dm, depart: d, arrive: a);
  }

  final int minutes;
  final int distanceMeters;
  final String depart;
  final String arrive;
}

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
  factory TransitItinerarySegment.fromJson(Map<String, Object?> j) {
    final jr = j['journey'];
    final raw = jr is Map ? TransitJourney.fromJson(jv.map(jr)) : null;
    LocationCoordinate? pt(String a, String b) =>
        switch ((jv.nullableDouble(j[a]), jv.nullableDouble(j[b]))) {
          (final x?, final y?) => LocationCoordinate(latitude: x, longitude: y),
          _ => null,
        };
    return _Seg(
      from: jv.string(j['from'], 'Origin'),
      to: jv.string(j['to'], 'Destination'),
      journey: (raw?.hasUsableTiming ?? false) ? raw : null,
      walkOption: _Opt.fromJson(j['walk']),
      driveOption: _Opt.fromJson(j['drive']),
      origin: pt('fromLat', 'fromLng'),
      destination: pt('toLat', 'toLng'),
      note: jv.nullableString(j['note']),
    );
  }
  final String from;
  final String to;
  final TransitJourney? journey;
  final TransitModeOption? walkOption;
  final TransitModeOption? driveOption;
  final LocationCoordinate? origin;
  final LocationCoordinate? destination;
  final String? note;
  bool get routable => journey != null;
  bool get hasModeOptions => walkOption != null || driveOption != null;
  bool get selectable => routable || hasModeOptions;
  TransitModeOption? optionFor(TransitRouteMode m) =>
      m == .walk ? walkOption : (m == .drive ? driveOption : null);
}

class TransitItineraryPager extends StatefulWidget {
  const TransitItineraryPager({required this.segments, super.key});
  factory TransitItineraryPager.fromJson(Map<String, Object?> j) => .new(
    segments: [for (final s in jv.mapList(j['segments'])) _Seg.fromJson(s)],
  );
  final List<TransitItinerarySegment> segments;
  @override
  State<TransitItineraryPager> createState() => _TransitItineraryPagerState();
}

class _TransitItineraryPagerState extends State<TransitItineraryPager> {
  late final _ctrl = PageController(initialPage: _page);
  late int _page = _initPage();
  bool _stepsOpen = false;
  String? _lastKey;
  final _modeByPage = <int, _M>{};
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant TransitItineraryPager old) {
    super.didUpdateWidget(old);
    if (_segKey(old.segments) == _segKey(widget.segments)) return;
    _modeByPage.clear();
    _page = _initPage();
    _sync(jump: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  int _initPage() {
    final s = widget.segments;
    final r = s.indexWhere((x) => x.journey?.recommended ?? false);
    return r >= 0 ? r : s.indexWhere((x) => x.selectable).clamp(0, s.length);
  }

  void _sync({bool jump = false}) {
    final jumped = jump && _ctrl.hasClients;
    if (jumped) _ctrl.jumpToPage(_page);
    final k = _segKey(widget.segments);
    if (_lastKey == k && !jump) return;
    _lastKey = k;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (jump && !jumped && _ctrl.hasClients) _ctrl.jumpToPage(_page);
      _selectPage(_page);
    });
  }

  _M? _modeFor(int i, _Seg s) =>
      (s.optionFor(_modeByPage[i] ?? .transit) != null
          ? _modeByPage[i]
          : null) ??
      (s.walkOption != null ? .walk : (s.driveOption != null ? .drive : null));

  void _selectPage(int i) {
    final sc = TransitRouteSelectionScope.maybeOf(context);
    if (sc == null || i < 0 || i >= widget.segments.length) return;
    final s = widget.segments[i];
    final m = s.journey != null ? _M.transit : _modeFor(i, s);
    final o = m == null ? null : s.optionFor(m);
    if (m == null || (s.journey == null && o == null)) {
      sc.clearRoute();
      return;
    }
    final j = s.journey ?? _walkJ(s, o!);
    final (a, b) = (s.origin, s.destination);
    sc.selectRoute(_Sel(journey: j, mode: m, origin: a, destination: b));
  }

  void _flipSteps() => setState(() => _stepsOpen = !_stepsOpen);

  @override
  Widget build(BuildContext context) {
    final segs = widget.segments;
    const e = TransitNoteCard(tone: .warning, text: _eMsg);
    if (segs.isEmpty) return e;
    final j = segs[_page.clamp(0, segs.length - 1)].journey;
    final multi = segs.length > 1;
    Widget item(BuildContext _, int i) => _tap(
      () => _selectPage(i),
      SingleChildScrollView(child: _pageBody(segs[i], i)),
    );
    final pager = PageView.builder(
      key: const ValueKey('itinerary-pager'),
      controller: _ctrl,
      itemCount: segs.length,
      onPageChanged: (i) {
        setState(() => _page = i);
        _selectPage(i);
      },
      itemBuilder: item,
    );
    const badge = TransitBadgePill(label: 'Saved itinerary');
    final ln = 'Leg ${_page + 1} of ${segs.length}';
    final leg = multi ? Text(ln, style: _T.monoBold) : null;
    final hdr = Row(children: [badge, const Spacer(), ?leg]);
    final ds = [for (var i = 0; i < segs.length; i++) _dot(i)];
    final dots = multi ? Row(mainAxisAlignment: .center, children: ds) : null;
    final h = exPadE(exHv(0, 5), TransitStepsToggleHint(open: _stepsOpen));
    final iw = j == null ? null : exTap(h, _flipSteps, 10);
    final tl = _stepsOpen ? j?.timeline : null;
    final st = tl == null ? null : TransitJourneySteps(timeline: tl);
    final pg = SizedBox(height: 196, child: pager);
    const pad = EdgeInsets.fromLTRB(16, 14, 16, 15);
    final col = exColS([hdr, pg, ?dots, ?iw, ?st], 8);
    return bayHopCard(padding: pad, child: col);
  }

  Widget _dot(int i) {
    final on = i == _page;
    final c = on ? _C.ink : _C.faintLine;
    final d = BoxDecoration(color: c, borderRadius: .circular(999));
    final box = AnimatedContainer(
      duration: _d180,
      margin: exHv(3, 4),
      width: on ? 18 : 7,
      height: 7,
      decoration: d,
    );
    void go() => _ctrl.animateToPage(i, duration: _d180, curve: Curves.easeOut);
    return _tap(go, box, ValueKey('itinerary-dot-$i'));
  }

  Widget _pageBody(_Seg seg, int i) {
    final j = seg.journey;
    final sel = _modeFor(i, seg) ?? .walk;
    final o = seg.optionFor(sel) ?? seg.walkOption ?? seg.driveOption;
    final (fl, dm) = (j?.fareLabel ?? '', o?.distanceMeters ?? 0);
    final t = exE(exTxt('${seg.from} → ${seg.to}', _T.bold15));
    final ms = _T.mono(size: 14, color: _C.ink);
    final f = fl.isEmpty ? null : Text(fl, style: ms);
    final d = dm > 0 ? formatDistanceMeters(dm.toDouble()) : '';
    final wc = _chip(i, .walk, seg.walkOption, sel);
    final dc = _chip(i, .drive, seg.driveOption, sel);
    const noT = 'Live transit times aren’t available for this leg.';
    Widget? sum;
    if (o != null) {
      final (m, dp, ar) = (o.minutes, o.depart, o.arrive);
      sum = _Hero.summary(duration: m, depart: dp, arrive: ar, rightTitle: d);
    }
    final kids = [
      exRowC([t, ?f], 8),
      if (j != null) ...[
        _Hero(journey: j, arrive: j.timeline.arrive),
        TransitLegChips(legs: j.legs),
      ] else if (sum != null) ...[
        sum,
        Wrap(spacing: 8, children: [?wc, ?dc]),
      ] else
        TransitNoteCard(tone: .warning, maxLines: 4, text: seg.note ?? noT),
    ];
    return exCol(kids, 12);
  }

  Widget? _chip(int i, _M m, _Opt? o, _M sel) {
    if (o == null) return null;
    final (w, on) = (m == .walk, sel == m);
    final fg = on ? Colors.white : _C.ink2;
    final ic = w
        ? PhosphorIconsRegular.personSimpleWalk
        : PhosphorIconsRegular.car;
    final st = _T.bold.copyWith(fontSize: 12.5, color: fg);
    final lbl = Text('${w ? 'Walk' : 'Drive'} · ${o.minutes} min', style: st);
    final k = [exIc(ic, 14, fg), lbl];
    final r = Row(mainAxisSize: .min, spacing: 6, children: k);
    final box = exBox(r, on ? _C.ink : _C.chipBg, 999, p: exHv(11, 7));
    void tap() {
      if (on) return;
      setState(() => _modeByPage[i] = m);
      _selectPage(i);
    }

    return _tap(tap, box, ValueKey('mode-chip-${w ? 'walk' : 'drive'}-$i'));
  }
}

TransitJourney _walkJ(_Seg s, _Opt o) {
  final w = {'type': 'walk', 'to': s.to, 'mins': o.minutes};
  final v = [
    s.from,
    s.to,
    o.depart,
    o.arrive,
    o.minutes,
    [w],
  ];
  return .fromJson(.fromIterables(_jk, v));
}

String _segKey(List<_Seg> segs) => segs
    .map((s) {
      final j = s.journey == null ? '' : transitJourneyStateKey(s.journey!);
      final (w, d) = (s.walkOption, s.driveOption);
      final (o, t) = (s.origin, s.destination);
      return '${s.from}>${s.to}>${s.note}>$j>${w?.minutes}:${w?.depart}>'
          '${d?.minutes}:${d?.depart}>${o?.latitude},${o?.longitude}>'
          '${t?.latitude},${t?.longitude}';
    })
    .join('||');
