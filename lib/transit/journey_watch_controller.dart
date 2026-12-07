import 'dart:async';

import 'package:bayhop/transit/journey_watch.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter/widgets.dart';

enum JourneyWatchStatus { idle, watching, delayed, missing, departed }

@immutable
class JourneyWatchState {
  const JourneyWatchState({
    required this.status,
    this.target,
    this.currentEstimateMinutes,
    this.driftMinutes,
  });
  const JourneyWatchState.idle() : this(status: .idle);
  final JourneyWatchStatus status;
  final JourneyWatchTarget? target;
  final int? currentEstimateMinutes;
  final int? driftMinutes;
}

class JourneyWatchController extends ChangeNotifier {
  JourneyWatchController({
    required this._client,
    required this._onReplan,
    this._now = DateTime.now,
    this.pollInterval = const Duration(seconds: 75),
  });

  final LiveDeparturesClient _client;
  final void Function(String requestText) _onReplan;
  final DateTime Function() _now;
  final Duration pollInterval;
  JourneyWatchState _state = const .idle();
  Timer? _timer;
  int _gen = 0;
  int _unknownStreak = 0;
  JourneyWatchStatus? _lastAlert;
  int _alertStreak = 0;
  bool _pollInFlight = false;
  bool _disposed = false;

  JourneyWatchState get state => _state;
  JourneyWatchTarget? get activeTarget =>
      _state.status == .departed ? null : _state.target;
  DateTime get currentTime => _now();
  void dismiss() => stopWatching();
  @visibleForTesting
  Future<void> pollNow() => activeTarget == null ? .value() : _poll(_gen);

  Future<bool> startWatching(JourneyWatchTarget target) async {
    stopWatching();
    final gen = _gen;
    WatchMatch? initial;
    if (target.source == .caltrain511) {
      initial = await _fetchMatch(target);
      if (_disposed || gen != _gen || initial.status == .unknown) return false;
    }
    _emit(.watching, target);
    _timer = .periodic(pollInterval, (_) => unawaited(_poll(gen)));
    if (initial != null) {
      _applyMatch(initial, gen);
    } else {
      unawaited(_poll(gen));
    }
    return true;
  }

  void stopWatching() {
    _cancelTimer();
    _unknownStreak = _alertStreak = 0;
    _lastAlert = null;
    _emit(.idle);
  }

  void replan() {
    final t = _state.target;
    final detail = switch (_state.status) {
      .delayed =>
        'is now estimated in ${_state.currentEstimateMinutes ?? 0} min '
            '(about +${(_state.driftMinutes ?? 0).abs()} min late).',
      .missing => 'no longer appears on the live board.',
      _ => null,
    };
    if (t == null || detail == null) return;
    _onReplan(
      'LIVE UPDATE from the live departures feed: the ${t.lineLabel} from '
      '${t.stationName} scheduled at ${t.originalDepart} $detail Replan my '
      'trip from ${t.journeyFrom} to ${t.journeyTo} leaving now; keep 1-3 best '
      'options.',
    );
    stopWatching();
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelTimer();
    super.dispose();
  }

  Future<void> _poll(int gen) async {
    final target = activeTarget;
    if (target == null || gen != _gen || _pollInFlight) return;
    _pollInFlight = true;
    try {
      final m = await _fetchMatch(target);
      if (!_disposed && gen == _gen) _applyMatch(m, gen);
    } finally {
      if (gen == _gen) _pollInFlight = false;
    }
  }

  Future<WatchMatch> _fetchMatch(JourneyWatchTarget target) async {
    try {
      final board = switch (target.source) {
        .bart => _client.fetchBartDepartures(target.stationIdentifier),
        .caltrain511 => _client.fetch511Departures(
          agency: 'CT',
          stopName: target.stationIdentifier,
          lineFilter: 'caltrain',
        ),
      };
      return matchWatchedDeparture(await board, target, _now());
    } on Object {
      return const .unknown();
    }
  }

  void _applyMatch(WatchMatch match, int gen) {
    final target = activeTarget;
    if (target == null || gen != _gen) return;
    if (match.status == .unknown) {
      if (++_unknownStreak >= 2) stopWatching();
      return;
    }
    _unknownStreak = 0;
    bool pastGrace(int d) => _now().isAfter(
      target.expectedBoardTime.add(Duration(minutes: d < 0 ? 5 : d + 5)),
    );
    if (match case WatchMatch(row: final r?, driftMinutes: final d?)) {
      if (r.minutes <= 0 || pastGrace(d)) return _depart(target, r.minutes, d);
      if (d <= 3) {
        _lastAlert = null;
        _alertStreak = 0;
      }
      return _emit(d <= 3 ? .watching : _alert(.delayed), target, r.minutes, d);
    }
    final (est, drift) = (_state.currentEstimateMinutes, _state.driftMinutes);
    if (pastGrace(drift ?? 0)) return _depart(target, est, drift);
    _emit(_alert(.missing), target, est, drift);
  }

  JourneyWatchStatus _alert(JourneyWatchStatus kind) {
    _alertStreak = _lastAlert == kind ? _alertStreak + 1 : 1;
    _lastAlert = kind;
    return _alertStreak >= 2 ? kind : .watching;
  }

  void _depart(JourneyWatchTarget t, int? est, int? drift) {
    _cancelTimer();
    _emit(.departed, t, est, drift);
  }

  void _emit(JourneyWatchStatus s, [JourneyWatchTarget? t, int? e, int? d]) {
    if (_disposed) return;
    _state = .new(
      status: s,
      target: t,
      currentEstimateMinutes: e,
      driftMinutes: d,
    );
    notifyListeners();
  }

  void _cancelTimer() {
    _gen++;
    _timer?.cancel();
    _timer = null;
    _pollInFlight = false;
  }
}

class JourneyWatchScope extends InheritedWidget {
  const JourneyWatchScope({
    required this.controller,
    required super.child,
    super.key,
  });
  final JourneyWatchController controller;
  static JourneyWatchController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<JourneyWatchScope>()
      ?.controller;
  @override
  bool updateShouldNotify(JourneyWatchScope oldWidget) =>
      controller != oldWidget.controller;
}
