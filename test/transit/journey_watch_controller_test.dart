import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JourneyWatchController', () {
    test(
      'requires two consecutive late matches and recovers immediately',
      () async {
        final clock = _FakeClock(DateTime(2026, 7, 10, 9));
        final client = _ScriptedClient([
          _board(minutes: 15),
          _board(minutes: 14),
          _board(minutes: 12),
        ]);
        final controller = _controller(client, clock);
        addTearDown(controller.dispose);

        expect(await controller.startWatching(_target()), isTrue);
        await _flush();
        expect(controller.state.status, JourneyWatchStatus.watching);

        await controller.pollNow();
        expect(controller.state.status, JourneyWatchStatus.delayed);

        await controller.pollNow();
        expect(controller.state.status, JourneyWatchStatus.watching);
        expect(controller.state.driftMinutes, 2);
      },
    );

    test(
      'Caltrain unknown probe fails closed and never starts polling',
      () async {
        final clock = _FakeClock(DateTime(2026, 7, 10, 9));
        final client = _ScriptedClient([_emptyBoard]);
        final controller = _controller(client, clock);
        addTearDown(controller.dispose);

        expect(
          await controller.startWatching(
            _target(source: JourneyWatchSource.caltrain511, lineId: 'caltrain'),
          ),
          isFalse,
        );
        expect(controller.state.status, JourneyWatchStatus.idle);
        expect(controller.activeTarget, isNull);
        expect(client.fetchCount, 1);

        await controller.pollNow();
        expect(client.fetchCount, 1);
      },
    );

    test('two unknown polls after a successful start stop quietly', () async {
      final clock = _FakeClock(DateTime(2026, 7, 10, 9));
      final client = _ScriptedClient([
        _board(minutes: 10),
        _emptyBoard,
        _emptyBoard,
      ]);
      final controller = _controller(client, clock);
      addTearDown(controller.dispose);

      await controller.startWatching(_target());
      await _flush();
      await controller.pollNow();
      expect(controller.state.status, JourneyWatchStatus.watching);
      await controller.pollNow();

      expect(controller.state.status, JourneyWatchStatus.idle);
      expect(controller.activeTarget, isNull);
    });

    test(
      'a zero-minute matched row expires as departed and stops polling',
      () async {
        final clock = _FakeClock(DateTime(2026, 7, 10, 9, 10));
        final client = _ScriptedClient([_board(minutes: 0)]);
        final controller = _controller(client, clock);
        addTearDown(controller.dispose);

        await controller.startWatching(
          _target(expectedBoardTime: DateTime(2026, 7, 10, 9, 10)),
        );
        await _flush();
        expect(controller.state.status, JourneyWatchStatus.departed);

        await controller.pollNow();
        expect(client.fetchCount, 1);
      },
    );

    test('replan sends the exact delayed request then stops', () async {
      final clock = _FakeClock(DateTime(2026, 7, 10, 9));
      final client = _ScriptedClient([
        _board(minutes: 15),
        _board(minutes: 14),
      ]);
      final requests = <String>[];
      final controller = _controller(client, clock, onReplan: requests.add);
      addTearDown(controller.dispose);

      await controller.startWatching(_target());
      await _flush();
      await controller.pollNow();
      controller.replan();

      expect(requests, hasLength(1));
      expect(
        requests.single,
        'LIVE UPDATE from the live departures feed: the Red Line from '
        'Downtown Berkeley scheduled at 9:10 is now estimated in 14 min '
        '(about +4 min late). Replan my trip from Downtown Berkeley to '
        'Powell St leaving now; keep 1-3 best options.',
      );
      expect(controller.state.status, JourneyWatchStatus.idle);
      expect(controller.activeTarget, isNull);
    });

    test('replan sends the exact missing request then stops', () async {
      final clock = _FakeClock(DateTime(2026, 7, 10, 9));
      final client = _ScriptedClient([
        _board(minutes: 30),
        _board(minutes: 29),
      ]);
      final requests = <String>[];
      final controller = _controller(client, clock, onReplan: requests.add);
      addTearDown(controller.dispose);

      await controller.startWatching(_target());
      await _flush();
      await controller.pollNow();
      expect(controller.state.status, JourneyWatchStatus.missing);
      controller.replan();

      expect(requests, hasLength(1));
      expect(
        requests.single,
        'LIVE UPDATE from the live departures feed: the Red Line from '
        'Downtown Berkeley scheduled at 9:10 no longer appears on the '
        'live board. Replan my trip from Downtown Berkeley to Powell St '
        'leaving now; keep 1-3 best options.',
      );
      expect(controller.state.status, JourneyWatchStatus.idle);
    });
  });
}

JourneyWatchController _controller(
  LiveDeparturesClient client,
  _FakeClock clock, {
  void Function(String)? onReplan,
}) => JourneyWatchController(
  client: client,
  onReplan: onReplan ?? (_) {},
  now: clock.call,
  pollInterval: const Duration(days: 1),
);

JourneyWatchTarget _target({
  JourneyWatchSource source = JourneyWatchSource.bart,
  String lineId = 'bart-red',
  DateTime? expectedBoardTime,
}) => JourneyWatchTarget(
  source: source,
  stationIdentifier: source == JourneyWatchSource.bart
      ? 'DBRK'
      : 'San Francisco Caltrain',
  lineId: lineId,
  travelTowardListEnd: true,
  toStationIndex: lineId == 'caltrain' ? 13 : 12,
  expectedBoardTime: expectedBoardTime ?? DateTime(2026, 7, 10, 9, 10),
  lineLabel: lineId == 'caltrain' ? 'Caltrain' : 'Red Line',
  stationName: source == JourneyWatchSource.bart
      ? 'Downtown Berkeley'
      : 'San Francisco Caltrain',
  journeyFrom: 'Downtown Berkeley',
  journeyTo: 'Powell St',
  originalDepart: '9:10',
);

LiveDepartureBoard _board({required int minutes}) => LiveDepartureBoard(
  station: 'Downtown Berkeley',
  departures: [
    LiveDeparture(
      line: 'bart-red',
      destination: 'Millbrae',
      minutes: minutes,
    ),
  ],
);

const _emptyBoard = LiveDepartureBoard(station: 'Station', departures: []);

class _FakeClock {
  _FakeClock(this.value);

  DateTime value;
  DateTime call() => value;
}

class _ScriptedClient extends LiveDeparturesClient {
  _ScriptedClient(this.results);

  final List<Object> results;
  int fetchCount = 0;

  Future<LiveDepartureBoard> _next() async {
    fetchCount++;
    final result = results.removeAt(0);
    if (result is Exception) throw result;
    return result as LiveDepartureBoard;
  }

  @override
  Future<LiveDepartureBoard> fetchBartDepartures(String stationAbbr) => _next();

  @override
  Future<LiveDepartureBoard> fetch511Departures({
    String? agency,
    String? agencyName,
    String? stopCode,
    String? stopName,
    String? lineFilter,
  }) => _next();
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}
