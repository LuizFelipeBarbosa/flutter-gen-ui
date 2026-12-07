import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const db = 'Downtown Berkeley';
  void eq(Object? a, Object? b) => expect(a, b);

  test('watchableLineStations matches line and stop registries', () {
    for (final e in watchableLineStations.entries) {
      expect(transitLines, contains(e.key));
      for (final s in e.value) {
        expect(resolveTransitRouteStop(s, lineId: e.key), isNotNull);
        if (e.key != 'caltrain') expect(resolveBartStation(s), isNotNull);
      }
    }
  });

  test('resolveJourneyWatchTarget resolves valid trips and rejects bad', () {
    final bart = _res(
      _j('Home', 'SFO', const [
        TransitLeg(type: .walk, from: 'Home', to: 'Berkeley BART', minutes: 4),
        TransitLeg(type: .change, station: 'Berkeley', minutes: 2),
        TransitLeg(
          type: .ride,
          line: 'bart-red',
          from: 'Berkeley',
          to: 'SFO',
          minutes: 55,
        ),
      ]),
      _t(9),
    )!;
    eq(
      [
        bart.stationIdentifier,
        bart.stationName,
        bart.expectedBoardTime,
        bart.travelTowardListEnd,
      ],
      ['DBRK', db, _t(9, 14), true],
    );

    final cal = _res(_s('caltrain', '4th & King', 'Palo Alto', 45), _t(9))!;
    eq(
      [cal.source, cal.stationIdentifier],
      [JourneyWatchSource.caltrain511, 'San Francisco Caltrain'],
    );
    eq(
      _res(_s('bart-red', db, 'South San Francisco', 45))?.stationIdentifier,
      'DBRK',
    );

    final roll = _res(
      _s('bart-red', db, 'SFO', 55, dep: '9:08 p.m.'),
      _t(21, 29),
    )!;
    eq(roll.expectedBoardTime, DateTime(2026, 7, 11, 21, 8));

    eq(_res(_s('muni-n', 'Embarcadero', 'Ocean Beach', 30)), null);
    eq(_res(_s('bart-red', db, 'Palo Alto', 45)), null);
    for (final d in ['soon', '']) {
      eq(_res(_s('bart-red', db, 'SFO', 55, dep: d)), null);
    }
  });

  test('matchWatchedDeparture handles direction, window, unknown', () {
    final target = _res(
      _s('bart-red', db, 'Powell St', 28, dep: '9:10'),
      _t(9),
    )!;
    WatchMatch match(List<LiveDeparture> deps, [int min = 0]) =>
        matchWatchedDeparture(
          LiveDepartureBoard(station: db, departures: deps),
          target,
          _t(9, min),
        );

    final opp = match([_d('bart-red', 'Richmond', 10)], 11);
    eq([opp.status, opp.row], [WatchMatchStatus.missing, null]);
    final short = match([_d('bart-red', 'Daly City', 13)]);
    eq(
      [short.status, short.row?.destination],
      [WatchMatchStatus.matched, 'Daly City'],
    );
    final within = match([_d('bart-red', 'Millbrae', 16)]);
    eq([within.status, within.driftMinutes], [WatchMatchStatus.matched, 6]);
    eq(
      match([_d('bart-red', 'Millbrae', 17)]).status,
      WatchMatchStatus.missing,
    );

    eq(match(const []).status, WatchMatchStatus.unknown);
    eq(
      match([_d('bart-blue', 'Daly City', 8)]).status,
      WatchMatchStatus.unknown,
    );
    final oppEarly = [_d('bart-red', 'Richmond', 8)];
    eq(match(oppEarly).status, WatchMatchStatus.unknown);
    eq(match(oppEarly, 11).status, WatchMatchStatus.missing);
  });
}

DateTime _t(int h, [int m = 0]) => DateTime(2026, 7, 10, h, m);
JourneyWatchTarget? _res(TransitJourney j, [DateTime? at]) =>
    resolveJourneyWatchTarget(j, now: at == null ? DateTime.now : () => at);

TransitJourney _s(
  String line,
  String f,
  String t,
  int m, {
  String dep = '9:08',
}) => _j(
  f,
  t,
  [TransitLeg(type: .ride, line: line, from: f, to: t, minutes: m)],
  dep: dep,
);

TransitJourney _j(
  String f,
  String t,
  List<TransitLeg> legs, {
  String dep = '9:08',
}) => TransitJourney(
  from: f,
  to: t,
  depart: dep,
  arrive: '10:00',
  duration: legs.fold(0, (s, l) => s + l.minutes),
  changes: 0,
  fare: '',
  crowd: '',
  legs: legs,
  recommended: false,
  tag: '',
);

LiveDeparture _d(String l, String dest, int m) =>
    LiveDeparture(line: l, destination: dest, minutes: m);
