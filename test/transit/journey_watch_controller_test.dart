import 'dart:async';

import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _B = LiveDepartureBoard;
typedef _C = JourneyWatchController;
typedef _S = JourneyWatchStatus;
const _db = 'Downtown Berkeley';

void main() {
  void eq(Object? a, Object? b) => expect(a, b);
  final reqs = <String>[];
  late _Cl cl;
  late bool ok;
  Future<_S> p(_C c) => c.pollNow().then((_) => c.state.status);
  Future<_C> go(_Cl client, {int m = 0, bool cal = false}) async {
    final c = _C(
      client: cl = client,
      onReplan: reqs.add,
      now: () => DateTime(2026, 7, 10, 9, m),
      pollInterval: const Duration(days: 1),
    );
    addTearDown(c.dispose);
    ok = await c.startWatching(_tgt(cal: cal));
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  test('watch lifecycle, failures, replan, and overlap guard', () async {
    final c = await go(_Cl.mins([15, 14, 12, null, null]));
    eq([ok, c.state.status], [true, _S.watching]);
    eq(await p(c), _S.delayed);
    eq([await p(c), c.state.driftMinutes], [_S.watching, 2]);
    eq(await p(c), _S.watching);
    eq([await p(c), c.activeTarget], [_S.idle, null]);
    final cal = await go(_Cl.mins([null]), cal: true);
    await cal.pollNow();
    eq([ok, cal.state.status], [false, _S.idle]);
    eq([cal.activeTarget, cl.fetches], [null, 1]);
    final dep = await go(_Cl.mins([0]), m: 10);
    await dep.pollNow();
    eq([dep.state.status, cl.fetches], [_S.departed, 1]);
    String msg(String body) =>
        'LIVE UPDATE from the live departures feed: the Red Line from $_db '
        'scheduled at 9:10 $body Replan my trip from $_db to Powell St '
        'leaving now; keep 1-3 best options.';
    final rc = await go(_Cl.mins([15, 14]));
    await rc.pollNow();
    rc.replan();
    eq(reqs.single, msg('is now estimated in 14 min (about +4 min late).'));
    eq([rc.state.status, rc.activeTarget], [_S.idle, null]);
    final mc = await go(_Cl.mins([30, 29]));
    eq(await p(mc), _S.missing);
    mc.replan();
    eq(reqs.last, msg('no longer appears on the live board.'));
    eq(mc.state.status, _S.idle);
    final gate = Completer<_B>();
    final gCl = _Cl((n) => n == 2 ? gate.future : Future.value(_b(10)));
    final oc = await go(gCl);
    final first = oc.pollNow();
    await oc.pollNow();
    eq(cl.fetches, 2);
    gate.complete(_b(10));
    await first;
    await oc.pollNow();
    eq(cl.fetches, 3);
  });
}

JourneyWatchTarget _tgt({bool cal = false}) => JourneyWatchTarget(
  source: cal ? .caltrain511 : .bart,
  stationIdentifier: cal ? 'San Francisco Caltrain' : 'DBRK',
  lineId: cal ? 'caltrain' : 'bart-red',
  travelTowardListEnd: true,
  toStationIndex: cal ? 13 : 12,
  expectedBoardTime: DateTime(2026, 7, 10, 9, 10),
  lineLabel: cal ? 'Caltrain' : 'Red Line',
  stationName: cal ? 'San Francisco Caltrain' : _db,
  journeyFrom: _db,
  journeyTo: 'Powell St',
  originalDepart: '9:10',
);
_B _b(int? m) => _B(
  station: _db,
  departures: [
    if (m != null)
      LiveDeparture(line: 'bart-red', destination: 'Millbrae', minutes: m),
  ],
);

class _Cl extends LiveDeparturesClient {
  _Cl(this._fn);
  _Cl.mins(List<int?> ms) : _fn = ((_) async => _b(ms.removeAt(0)));
  final Future<_B> Function(int) _fn;
  int fetches = 0;
  @override
  Future<_B> fetchBartDepartures(String s) => _fn(++fetches);
  @override
  Future<_B> fetch511Departures({
    String? agency,
    String? agencyName,
    String? stopCode,
    String? stopName,
    String? lineFilter,
  }) => _fn(++fetches);
}
