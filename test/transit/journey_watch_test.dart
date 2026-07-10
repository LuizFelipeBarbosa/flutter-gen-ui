import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('watchableLineStations', () {
    test('stays consistent with line and stop registries', () {
      for (final entry in watchableLineStations.entries) {
        expect(transitLines, contains(entry.key));
        for (final station in entry.value) {
          expect(
            resolveTransitRouteStop(station, lineId: entry.key),
            isNotNull,
            reason: '${entry.key}: $station must resolve through route stops',
          );
          if (entry.key != 'caltrain') {
            expect(
              resolveBartStation(station),
              isNotNull,
              reason: '${entry.key}: $station must resolve through BART',
            );
          }
        }
      }
    });
  });

  group('resolveJourneyWatchTarget', () {
    test('resolves a BART alias and includes all pre-ride minutes', () {
      final target = resolveJourneyWatchTarget(
        _journey(
          from: 'Home',
          to: 'SFO',
          legs: const [
            TransitLeg(
              type: TransitLegType.walk,
              from: 'Home',
              to: 'Berkeley BART',
              minutes: 4,
            ),
            TransitLeg(
              type: TransitLegType.change,
              station: 'Berkeley',
              minutes: 2,
            ),
            TransitLeg(
              type: TransitLegType.ride,
              line: 'bart-red',
              from: 'Berkeley',
              to: 'SFO',
              minutes: 55,
            ),
          ],
        ),
        now: () => DateTime(2026, 7, 10, 9),
      );

      expect(target, isNotNull);
      expect(target!.stationIdentifier, 'DBRK');
      expect(target.stationName, 'Downtown Berkeley');
      expect(target.expectedBoardTime, DateTime(2026, 7, 10, 9, 14));
      expect(target.travelTowardListEnd, isTrue);
    });

    test('resolves Caltrain with the registry stop name', () {
      final target = resolveJourneyWatchTarget(
        _journey(
          from: '4th & King',
          to: 'Palo Alto',
          legs: const [
            TransitLeg(
              type: TransitLegType.ride,
              line: 'caltrain',
              from: '4th & King',
              to: 'Palo Alto',
              minutes: 45,
            ),
          ],
        ),
        now: () => DateTime(2026, 7, 10, 9),
      );

      expect(target!.source, JourneyWatchSource.caltrain511);
      expect(target.stationIdentifier, 'San Francisco Caltrain');
    });

    test('rejects unsupported lines and unparseable clocks', () {
      expect(
        resolveJourneyWatchTarget(
          _journey(
            from: 'Embarcadero',
            to: 'Ocean Beach',
            legs: const [
              TransitLeg(
                type: TransitLegType.ride,
                line: 'muni-n',
                from: 'Embarcadero',
                to: 'Ocean Beach',
                minutes: 30,
              ),
            ],
          ),
        ),
        isNull,
      );
      for (final depart in ['soon', '']) {
        expect(
          resolveJourneyWatchTarget(
            _bartJourney(depart: depart),
          ),
          isNull,
        );
      }
    });

    test('fails closed when a stop alias resolves to the wrong operator', () {
      final journey = _journey(
        from: 'Downtown Berkeley',
        to: 'South San Francisco',
        legs: const [
          TransitLeg(
            type: TransitLegType.ride,
            line: 'bart-red',
            from: 'Downtown Berkeley',
            to: 'South San Francisco',
            minutes: 45,
          ),
        ],
      );

      expect(resolveJourneyWatchTarget(journey), isNull);
    });

    test('tolerates am/pm and rolls only after the 20-minute window', () {
      final target = resolveJourneyWatchTarget(
        _bartJourney(depart: '9:08 p.m.'),
        now: () => DateTime(2026, 7, 10, 21, 29),
      );
      expect(target!.expectedBoardTime, DateTime(2026, 7, 11, 21, 8));
    });
  });

  group('matchWatchedDeparture', () {
    final target = resolveJourneyWatchTarget(
      _journey(
        from: 'Downtown Berkeley',
        to: 'Powell St',
        depart: '9:10',
        legs: const [
          TransitLeg(
            type: TransitLegType.ride,
            line: 'bart-red',
            from: 'Downtown Berkeley',
            to: 'Powell St',
            minutes: 28,
          ),
        ],
      ),
      now: () => DateTime(2026, 7, 10, 9),
    )!;

    test('rejects an opposite-direction row with the exact same line id', () {
      final match = matchWatchedDeparture(
        _board(const [
          LiveDeparture(
            line: 'bart-red',
            destination: 'Richmond',
            minutes: 10,
          ),
        ]),
        target,
        DateTime(2026, 7, 10, 9, 11),
      );
      expect(match.status, WatchMatchStatus.missing);
      expect(match.row, isNull);
    });

    test('accepts a direction-compatible short turn beyond the leg end', () {
      final match = matchWatchedDeparture(
        _board(const [
          LiveDeparture(
            line: 'bart-red',
            destination: 'Daly City',
            minutes: 13,
          ),
        ]),
        target,
        DateTime(2026, 7, 10, 9),
      );
      expect(match.status, WatchMatchStatus.matched);
      expect(match.row!.destination, 'Daly City');
    });

    test(
      'uses the six-minute matching window with expected time remaining',
      () {
        final within = matchWatchedDeparture(
          _board(const [
            LiveDeparture(
              line: 'bart-red',
              destination: 'Millbrae',
              minutes: 16,
            ),
          ]),
          target,
          DateTime(2026, 7, 10, 9),
        );
        final outside = matchWatchedDeparture(
          _board(const [
            LiveDeparture(
              line: 'bart-red',
              destination: 'Millbrae',
              minutes: 17,
            ),
          ]),
          target,
          DateTime(2026, 7, 10, 9),
        );
        expect(within.status, WatchMatchStatus.matched);
        expect(within.driftMinutes, 6);
        expect(outside.status, WatchMatchStatus.missing);
      },
    );

    test('distinguishes unknown from grounded missing', () {
      expect(
        matchWatchedDeparture(
          _board(const []),
          target,
          DateTime(2026, 7, 10, 9),
        ).status,
        WatchMatchStatus.unknown,
      );
      expect(
        matchWatchedDeparture(
          _board(const [
            LiveDeparture(
              line: 'bart-blue',
              destination: 'Daly City',
              minutes: 8,
            ),
          ]),
          target,
          DateTime(2026, 7, 10, 9),
        ).status,
        WatchMatchStatus.unknown,
      );

      final opposite = _board(const [
        LiveDeparture(
          line: 'bart-red',
          destination: 'Richmond',
          minutes: 8,
        ),
      ]);
      expect(
        matchWatchedDeparture(
          opposite,
          target,
          DateTime(2026, 7, 10, 9),
        ).status,
        WatchMatchStatus.unknown,
      );
      expect(
        matchWatchedDeparture(
          opposite,
          target,
          DateTime(2026, 7, 10, 9, 11),
        ).status,
        WatchMatchStatus.missing,
      );
    });
  });
}

TransitJourney _bartJourney({String depart = '9:08'}) => _journey(
  from: 'Downtown Berkeley',
  to: 'SFO',
  depart: depart,
  legs: const [
    TransitLeg(
      type: TransitLegType.ride,
      line: 'bart-red',
      from: 'Downtown Berkeley',
      to: 'SFO',
      minutes: 55,
    ),
  ],
);

TransitJourney _journey({
  required String from,
  required String to,
  required List<TransitLeg> legs,
  String depart = '9:08',
}) => TransitJourney(
  from: from,
  to: to,
  depart: depart,
  arrive: '10:00',
  duration: legs.fold(0, (total, leg) => total + leg.minutes),
  changes: 0,
  fare: '',
  crowd: '',
  legs: legs,
  recommended: false,
  tag: '',
);

LiveDepartureBoard _board(List<LiveDeparture> departures) =>
    LiveDepartureBoard(station: 'Downtown Berkeley', departures: departures);
