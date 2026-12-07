import 'dart:convert';

import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

typedef _M = Map<String, Object?>;
typedef _Src = LiveDeparturesSource;

void main() {
  const db = 'Downtown Berkeley';
  const emb = 'Embarcadero';
  const kc = "King's Cross";
  void eq(Object? a, Object? b) => expect(a, b);
  void has(String s) => expect(find.text(s), findsOneWidget);
  void hasAll(String pipe) => pipe.split(' | ').forEach(has);
  void hasSub(String s) => expect(find.textContaining(s), findsOneWidget);
  void none(String s) => expect(find.text(s), findsNothing);
  Future<void> card(WidgetTester t, _M j) => _p(t, _card(j));
  Future<void> clear(WidgetTester t) => t.pumpWidget(const SizedBox.shrink());
  Future<void> tap(WidgetTester t, String s) async {
    await t.tap(find.text(s));
    await t.pump();
  }

  Future<void> live(WidgetTester t, Widget w) async {
    await _p(t, w);
    await t.pump();
  }

  Future<void> dep(WidgetTester t, String st, String list, [String? s]) {
    final sl = s == null ? '' : ', "statusLabel":"$s"';
    final j = _json('{"station":"$st", "live":true$sl, "list":[$list]}');
    return _p(t, TransitDeparturesCard.fromJson(j));
  }

  testWidgets('TransitJourneyCard renders, selects, rejects 0m', (t) async {
    TransitJourney? sel;
    Future<void> show(_M j) => live(
      t,
      TransitRouteSelectionScope(
        onRouteSelected: (s) => sel = s.journey,
        child: _card(j),
      ),
    );
    await show(_j());
    hasAll('Recommended | 9:05 → 10:03 | BART Red · 58m | Ride to SFO');
    hasSub('Depart $db');
    hasSub('Arrive SFO');
    eq(sel?.to, 'SFO');
    sel = null;
    await show(
      _j1('Coffee', 'Museum', '9:00', '9:00', 0, 'regional-transit', 0),
    );
    eq(sel, null);
    expect(find.byType(TransitNoteCard), findsOneWidget);
    hasSub('Transit timing is unavailable');
    none('0');
    await show(_j(r: false));
    eq(sel, null);
    await t.tap(find.byType(TransitJourneyCard));
    await t.pump();
    eq(sel?.from, db);
  });

  test('fareLabel, leg/departure metadata, board fromJson', () {
    const fares =
        '11.95=\u002411.95|\u00244.20=\u00244.20|£2.80=£2.80|¥210=¥210|'
        '2.40 PLN=2.40 PLN|3.75-10.50=\u00243.75-10.50|=';
    for (final p in fares.split('|')) {
      final kv = p.split('=');
      final f = TransitJourney.fromJson({
        'from': 'A',
        'to': 'B',
        'fare': kv[0],
      }).fareLabel;
      eq(f, kv[1]);
    }
    final leg = TransitLeg.fromJson(
      _json(
        '{"type":"ride", "line":"regional-rail", "from":"$kc", "to":"Oxford", '
        '"mins":12, "lineColor":"0019A8", "lineLabel":"Victoria", '
        '"operatorName":"TfL"}',
      ),
    );
    eq(
      [leg.lineColor, leg.lineLabel, leg.operatorName],
      ['0019A8', 'Victoria', 'TfL'],
    );
    final c = leg.copyWith(minutes: 20, stops: 4);
    eq(
      [c.lineColor, c.lineLabel, c.operatorName, c.minutes, c.stops],
      ['0019A8', 'Victoria', 'TfL', 20, 4],
    );
    final d = TransitDeparture.fromJson(
      _json(
        '{"line":"regional-bus", "dest":"Airport", '
        '"mins":6, "lineColor":"E8B62C"}',
      ),
    );
    eq(
      [d.lineColorHex, d.resolvedLine.color],
      ['E8B62C', const Color(0xFFE8B62C)],
    );
    LiveTransitDeparturesBoard bd(String s) =>
        LiveTransitDeparturesBoard.fromJson(_json(s));
    final g = bd(
      '{"source":"global", "stopName":"$kc", "lat":51.5308, '
      '"lng":-0.1238, "radiusMeters":500, "lineFilter":"Victoria"}',
    );
    final gr = g.request;
    eq(
      [gr.source, gr.stopName, gr.lat, gr.lng],
      [_Src.global, kc, 51.5308, -0.1238],
    );
    eq([gr.radiusMeters, gr.lineFilter, g.displayName], [500, 'Victoria', kc]);
    final n = bd('{"stopName":"Shibuya"}').request;
    eq([n.source, n.stopName], [_Src.global, 'Shibuya']);
    final co = bd('{"lat":35.6595, "lng":139.7005}').request;
    eq([co.source, co.lat, co.lng], [_Src.global, 35.6595, 139.7005]);
    final bt = bd('{"stationAbbr":"EMBR", "stationName":"$emb"}');
    eq(
      [bt.request.source, bt.request.stationAbbr, bt.displayName],
      [_Src.bart, 'EMBR', emb],
    );
    final sf = bd('{"agency":"SF", "stopCode":"15184"}').request;
    eq([sf.source, sf.agency, sf.stopCode], [_Src.sf511, 'SF', '15184']);
    final df = bd('{}').request;
    eq([df.source, df.stationAbbr], [_Src.bart, 'EMBR']);
  });

  testWidgets('TransitLegChips, OAK connector, timing edges', (t) async {
    const chips = TransitLegChips(
      legs: [
        TransitLeg(type: .walk, minutes: 4, to: 'Station'),
        TransitLeg(type: .ride, minutes: 17, line: 'muni-n'),
        TransitLeg(type: .change, minutes: 5, station: emb),
        TransitLeg(type: .ride, minutes: 30, line: 'caltrain'),
      ],
    );
    await _p(t, chips);
    hasAll('4 min | Caltrain · 30m');
    expect(find.byIcon(PhosphorIconsRegular.personSimpleWalk), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.arrowRight), findsOneWidget);
    final muni = lineFor('muni-n');
    eq(
      t.widget<Text>(find.text('Muni N Judah · 17m')).style?.color,
      muni.textColor,
    );
    eq(_chipColor(t, 'Muni N Judah · 17m'), muni.color);
    await card(
      t,
      _json(
        '{"recommended":true, "from":"$db", "to":"Oakland Airport", '
        '"depart":"11:12", "arrive":"12:10", "duration":58, "changes":1, '
        '"legs":[{"type":"ride", "line":"bart-orange", "from":"$db", '
        '"to":"Coliseum", "mins":25, "stops":9}, '
        '{"type":"change", "station":"Coliseum", "mins":4}, '
        '{"type":"ride", "line":"bart-beige", "from":"Coliseum", '
        '"to":"Oakland Airport", "mins":30, "stops":2}]}',
      ),
    );
    hasAll('38 | 11:12 → 11:50');
    hasSub('Arrive Oakland Airport');
    hasSub('1 stops · 9 min');
    await card(
      t,
      _j1(
        'MacArthur',
        'SFO',
        '10:00',
        '10:30',
        30,
        'bart-beige',
        30,
        ', "stops":7',
      ),
    );
    has('10:00 → 10:30');
    hasSub('7 stops · 30 min');
    await card(t, _j(a: '9:25', dur: 20));
    hasAll('20 | 9:05 → 9:25');
    await card(t, _j(a: null, dur: null));
    hasAll('58 | 9:05 → 10:03');
    await card(t, _j(a: '--:--', dur: null));
    hasAll('58 | 9:05 → 10:03');
    expect(find.textContaining('--:--'), findsNothing);
    await card(t, _j1('A', 'B', '23:50', null, null, 'regional-transit', 20));
    has('23:50 → 0:10');
  });

  testWidgets('TransitDeparturesCard rows, 511, times, colors', (t) async {
    await dep(
      t,
      emb,
      '{"line":"bart-yellow", "dest":"SFO / Millbrae", "plat":"2", "mins":2}, '
      '{"line":"muni-n", "dest":"Ocean Beach", "mins":3}',
    );
    hasAll('$emb | LIVE | SFO / Millbrae | Ocean Beach | 2');
    await dep(
      t,
      'Ferry Building',
      '{"line":"regional-ferry", "lineLabel":"Larkspur Ferry", '
          '"operatorName":"Golden Gate Ferry", "mode":"ferry", '
          '"dest":"Larkspur", "mins":5}',
    );
    hasAll(
      'Ferry Building | Larkspur | Larkspur Ferry - Golden Gate Ferry - ferry',
    );
    const t912 = '2026-06-26T09:12:00-07:00';
    const t900 = '2026-06-26T09:00:00-07:00';
    String tm(String l, String d, int m, String t, String k, String st) =>
        '{"line":"$l", "dest":"$d", "mins":$m, "serviceTime":"$t", '
        '"serviceTimeKind":"$k", "timeStatusLabel":"$st"}';
    await dep(
      t,
      emb,
      tm('muni-n', 'Ocean Beach', 4, t912, 'ExpectedDepartureTime', 'Expected'),
      'Expected',
    );
    hasAll('Expected | 9:12 AM | Expected - 4 min');
    await dep(
      t,
      emb,
      tm('muni-t', 'Sunnydale', 0, t900, 'AimedDepartureTime', 'Scheduled'),
    );
    hasAll('9:00 AM | Scheduled - Now');
    await dep(
      t,
      emb,
      tm(
        'bart-red',
        'Richmond',
        4,
        t912,
        'RelativeDepartureMinutes',
        'BART estimate',
      ),
    );
    none('9:12 AM');
    none('BART estimate - 4 min');
    hasAll('4 | min | Richmond');
    const tfl =
        ', "lineColor":"0019A8", "lineLabel":"Victoria", '
        '"operatorName":"TfL"';
    await card(
      t,
      _j1(kc, 'Oxford', '9:00', '9:12', 12, 'regional-rail', 12, tfl),
    );
    has('TfL Victoria · 12m');
    hasSub('TfL Victoria · 12 min');
    eq(_chipColor(t, 'TfL Victoria · 12m'), const Color(0xFF0019A8));
    await card(t, _j(x: ', "lineColor":"00FF00"'));
    eq(_chipColor(t, 'BART Red · 58m'), lineFor('bart-red').color);
    await dep(
      t,
      'Transit',
      '{"line":"regional-bus", "dest":"Airport", "mins":6, '
          '"lineColor":"E8B62C"}',
    );
    eq(
      t.widget<BayHopLineBullet>(find.byType(BayHopLineBullet)).color,
      const Color(0xFFE8B62C),
    );
  });

  testWidgets('LiveBart and LiveTransit boards fallback & poll', (t) async {
    Widget bart(String a, String n, LiveDeparturesClient c) =>
        LiveBartDeparturesBoard(stationAbbr: a, stationName: n, client: c);
    final failCl = FakeLiveDeparturesClient(
      onFetch: (_) async => throw const BartDeparturesException('k'),
    );
    await live(t, bart('EMBR', emb, failCl));
    expect(find.byType(TransitNoteCard), findsNothing);
    hasAll(
      'BART offline estimates - retrying | $emb | Estimated | SFO / Millbrae',
    );
    none('LIVE');
    await clear(t);
    var calls = 0;
    const wcB = LiveDepartureBoard(
      station: 'Walnut Creek',
      departures: [
        LiveDeparture(line: 'bart-yellow', destination: 'Antioch', minutes: 4),
      ],
    );
    final cacheCl = FakeLiveDeparturesClient(
      onFetch: (_) async =>
          ++calls == 1 ? wcB : throw const BartDeparturesException('n'),
    );
    await live(t, bart('WCRK', 'Walnut Creek', cacheCl));
    has('LIVE');
    await t.pump(const Duration(seconds: 30));
    await t.pump();
    hasAll('Cached | Antioch');
    hasSub('BART cached departures');
    none('LIVE');
    await clear(t);
    var n = 0;
    final base = FakeLiveDeparturesClient();
    final c1 = FakeLiveDeparturesClient(
      onFetch: (r) {
        n++;
        return base.fetch(r);
      },
    );
    await live(
      t,
      LiveTransitDeparturesBoard(
        request: const LiveDeparturesRequest.bart(stationAbbr: 'EMBR'),
        client: c1,
      ),
    );
    eq(n, 1);
    void life(AppLifecycleState s) =>
        t.binding.handleAppLifecycleStateChanged(s);
    life(.paused);
    await t.pump(const Duration(seconds: 61));
    eq(n, 1);
    life(.resumed);
    await t.pump();
    eq(n, 2);
    await t.pump(const Duration(seconds: 31));
    eq(n, 3);
    await clear(t);
    const req = LiveDeparturesRequest.global(
      stopName: kc,
      lat: 51.5308,
      lng: -0.1238,
    );
    final c2 = FakeLiveDeparturesClient(
      onFetch: (_) async => throw const LiveDeparturesException('none'),
    );
    await live(
      t,
      LiveTransitDeparturesBoard(request: req, displayName: kc, client: c2),
    );
    expect(find.byType(TransitNoteCard), findsOneWidget);
    expect(find.byType(TransitDeparturesCard), findsNothing);
    hasSub('Could not reach');
    await clear(t);
  });

  testWidgets('Alert, ExploreBranch, FollowUps, Delegate, Watch', (t) async {
    const alert = TransitAlertCard(
      line: 'bart-yellow',
      status: 'minor',
      detail: 'About 10-minute delays.',
    );
    await _p(t, alert);
    hasAll('Yellow Line | Minor delays');
    hasSub('10-minute delays');
    String? act;
    _M? ctx;
    void onAct(String n, _M c) {
      act = n;
      ctx = c;
    }

    final br = TransitExploreBranch(
      title: 'Explore near SFO',
      subtitle: 'Food',
      badge: 'Explore',
      destination: 'SFO',
      query: 'Explore near SFO',
      onAction: onAct,
    );
    await _p(t, br);
    await tap(t, 'Explore near SFO');
    eq(
      [act, ctx?['query'], ctx?['destination']],
      ['open_explore', 'Explore near SFO', 'SFO'],
    );
    const fups = [
      SuggestedFollowUp(label: 'Leave after 6 pm', query: 'BART 6 pm'),
      SuggestedFollowUp(label: 'Compare with ferry', query: 'Ferry'),
    ];
    await _p(t, SuggestedFollowUps(suggestions: fups, onAction: onAct));
    has('Compare with ferry');
    await tap(t, 'Leave after 6 pm');
    eq(
      [act, ctx?['query'], ctx?['label']],
      ['follow_up', 'BART 6 pm', 'Leave after 6 pm'],
    );
    final sugs = <String>[];
    final del = TransitActionDelegate(
      onOpenExplore: null,
      onSuggestion: sugs.add,
      itineraryController: null,
    );
    final ev = UserActionEvent(
      name: 'follow_up',
      sourceComponentId: 'root',
      context: const {'query': 'BART 6 pm', 'label': 'Leave after 6 pm'},
    );
    final ok = del.handleEvent(
      t.element(find.byType(Scaffold)),
      ev,
      FakeSurfaceContext(),
      (_, _, _, _) => const SizedBox.shrink(),
    );
    eq(
      [ok, sugs],
      [
        true,
        ['BART 6 pm'],
      ],
    );

    var now = DateTime(2026, 7, 10, 9);
    final wc = _watch(() => now);
    final bJ = _j(r: false, d: '9:10', a: '10:05');
    final rJ = _j1(
      'Oakland',
      'San Jose',
      '9:10',
      '10:05',
      55,
      'regional-rail',
      55,
    );
    final col = Column(children: [_card(bJ), _card(rJ)]);
    await _p(t, JourneyWatchScope(controller: wc, child: col));
    has('Watch');
    await tap(t, 'Watch');
    eq(
      [wc.activeTarget != null, wc.state.status],
      [true, JourneyWatchStatus.watching],
    );
    has('Watching');
    now = DateTime(2026, 7, 10, 9, 35);
    final shifted = _j(r: false, d: '9:10', a: '10:08');
    final tgt = resolveJourneyWatchTarget(
      TransitJourney.fromJson(shifted),
      now: () => now,
    )!;
    eq(
      [tgt != wc.activeTarget, wc.activeTarget!.sameJourneyAs(tgt)],
      [true, true],
    );
    await _p(t, JourneyWatchScope(controller: wc, child: _card(shifted)));
    has('Watching');
    await tap(t, 'Watching');
    eq([wc.activeTarget, wc.state.status], [null, JourneyWatchStatus.idle]);
    has('Watch');
  });
}

_M _json(String s) => jsonDecode(s) as _M;
Future<void> _p(WidgetTester t, Widget w) =>
    pumpApp(t, SingleChildScrollView(child: w));
TransitJourneyCard _card(_M j) => TransitJourneyCard.fromJson(j);
Color? _chipColor(WidgetTester t, String label) {
  final box = find
      .ancestor(of: find.text(label), matching: find.byType(Container))
      .first;
  return (t.widget<Container>(box).decoration as BoxDecoration?)?.color;
}

_M _j({
  bool r = true,
  String d = '9:05',
  String? a = '10:03',
  int? dur = 58,
  String x = '',
}) => _j1('Downtown Berkeley', 'SFO', d, a, dur, 'bart-red', 58, x, r);
_M _j1(
  String f,
  String to,
  String d,
  String? a,
  int? dur,
  String l,
  int m, [
  String x = '',
  bool r = true,
]) {
  final ar = a == null ? '' : ', "arrive":"$a"';
  final du = dur == null ? '' : ', "duration":$dur';
  return _json(
    '{"recommended":$r, "tag":"Direct", "from":"$f", "to":"$to", '
    '"depart":"$d"$ar$du, "changes":0, "fare":"11.95", "legs":[{"type":"ride", '
    '"line":"$l", "from":"$f", "to":"$to", "mins":$m$x}]}',
  );
}

JourneyWatchController _watch(DateTime Function() now) {
  const day = Duration(days: 1);
  final c = JourneyWatchController(
    client: _StableBart(),
    onReplan: (_) {},
    now: now,
    pollInterval: day,
  );
  addTearDown(c.dispose);
  return c;
}

class _StableBart extends LiveDeparturesClient {
  @override
  Future<LiveDepartureBoard> fetchBartDepartures(String s) async =>
      const LiveDepartureBoard(
        station: 'Downtown Berkeley',
        departures: [
          LiveDeparture(line: 'bart-red', destination: 'Millbrae', minutes: 10),
        ],
      );
}
