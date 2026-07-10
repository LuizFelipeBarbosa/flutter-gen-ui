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

  const JourneyWatchState.idle()
    : status = JourneyWatchStatus.idle,
      target = null,
      currentEstimateMinutes = null,
      driftMinutes = null;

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

  JourneyWatchState _state = const JourneyWatchState.idle();
  Timer? _timer;
  int _watchGeneration = 0;
  int _unknownStreak = 0;
  _AlertOutcome? _lastAlertOutcome;
  int _alertStreak = 0;
  bool _disposed = false;

  JourneyWatchState get state => _state;
  JourneyWatchTarget? get activeTarget =>
      _state.status == JourneyWatchStatus.departed ? null : _state.target;
  DateTime get currentTime => _now();

  /// Starts a single journey watch.
  ///
  /// BART commits optimistically and returns `true` before its immediate poll
  /// finishes. Caltrain returns `true` only after its first fetch produces a
  /// non-unknown match result; otherwise it remains idle and returns `false`.
  Future<bool> startWatching(JourneyWatchTarget target) async {
    stopWatching();
    final generation = _watchGeneration;

    if (target.source == JourneyWatchSource.caltrain511) {
      final match = await _fetchMatch(target);
      if (_disposed || generation != _watchGeneration) return false;
      if (match.status == WatchMatchStatus.unknown) return false;

      _commitWatch(target);
      _applyMatch(match, generation: _watchGeneration);
      return true;
    }

    _commitWatch(target);
    unawaited(_poll(_watchGeneration));
    return true;
  }

  void stopWatching() {
    _watchGeneration++;
    _timer?.cancel();
    _timer = null;
    _unknownStreak = 0;
    _lastAlertOutcome = null;
    _alertStreak = 0;
    _setState(const JourneyWatchState.idle());
  }

  void dismiss() => stopWatching();

  void replan() {
    final current = _state;
    final target = current.target;
    if (target == null) return;

    final request = switch (current.status) {
      JourneyWatchStatus.delayed => _delayedReplanText(current, target),
      JourneyWatchStatus.missing => _missingReplanText(target),
      _ => null,
    };
    if (request == null) return;

    _onReplan(request);
    stopWatching();
  }

  /// Runs one poll without waiting for the periodic timer.
  @visibleForTesting
  Future<void> pollNow() async {
    final target = activeTarget;
    if (target == null || _state.status == JourneyWatchStatus.departed) return;
    await _poll(_watchGeneration);
  }

  void _commitWatch(JourneyWatchTarget target) {
    _setState(
      JourneyWatchState(status: JourneyWatchStatus.watching, target: target),
    );
    final generation = _watchGeneration;
    _timer = Timer.periodic(pollInterval, (_) {
      unawaited(_poll(generation));
    });
  }

  Future<void> _poll(int generation) async {
    final target = activeTarget;
    if (target == null || generation != _watchGeneration) return;

    final match = await _fetchMatch(target);
    if (_disposed || generation != _watchGeneration) return;
    _applyMatch(match, generation: generation);
  }

  Future<WatchMatch> _fetchMatch(JourneyWatchTarget target) async {
    try {
      final board = switch (target.source) {
        JourneyWatchSource.bart => _client.fetchBartDepartures(
          target.stationIdentifier,
        ),
        JourneyWatchSource.caltrain511 => _client.fetch511Departures(
          agency: 'CT',
          stopName: target.stationIdentifier,
          lineFilter: 'caltrain',
        ),
      };
      return matchWatchedDeparture(await board, target, _now());
    } on Exception {
      return const WatchMatch.unknown();
    }
  }

  void _applyMatch(WatchMatch match, {required int generation}) {
    final target = activeTarget;
    if (target == null || generation != _watchGeneration) return;

    if (match.status == WatchMatchStatus.unknown) {
      _unknownStreak++;
      if (_unknownStreak >= 2) stopWatching();
      return;
    }
    _unknownStreak = 0;

    if (match.status == WatchMatchStatus.matched) {
      final row = match.row!;
      final drift = match.driftMinutes!;
      if (row.minutes <= 0) {
        _depart(target, estimate: row.minutes, drift: drift);
        return;
      }

      if (_isPastGraceWindow(target, drift)) {
        _depart(target, estimate: row.minutes, drift: drift);
        return;
      }

      if (drift <= 3) {
        _resetAlertStreak();
        _setState(
          JourneyWatchState(
            status: JourneyWatchStatus.watching,
            target: target,
            currentEstimateMinutes: row.minutes,
            driftMinutes: drift,
          ),
        );
        return;
      }

      _recordAlertOutcome(_AlertOutcome.delayed);
      _setState(
        JourneyWatchState(
          status: _alertStreak >= 2
              ? JourneyWatchStatus.delayed
              : JourneyWatchStatus.watching,
          target: target,
          currentEstimateMinutes: row.minutes,
          driftMinutes: drift,
        ),
      );
      return;
    }

    if (_isPastGraceWindow(target, _state.driftMinutes ?? 0)) {
      _depart(
        target,
        estimate: _state.currentEstimateMinutes,
        drift: _state.driftMinutes,
      );
      return;
    }

    _recordAlertOutcome(_AlertOutcome.missing);
    _setState(
      JourneyWatchState(
        status: _alertStreak >= 2
            ? JourneyWatchStatus.missing
            : JourneyWatchStatus.watching,
        target: target,
        currentEstimateMinutes: _state.currentEstimateMinutes,
        driftMinutes: _state.driftMinutes,
      ),
    );
  }

  bool _isPastGraceWindow(JourneyWatchTarget target, int observedDrift) {
    final graceMinutes = observedDrift < 0 ? 5 : observedDrift + 5;
    return _now().isAfter(
      target.expectedBoardTime.add(Duration(minutes: graceMinutes)),
    );
  }

  void _depart(
    JourneyWatchTarget target, {
    required int? estimate,
    required int? drift,
  }) {
    _watchGeneration++;
    _timer?.cancel();
    _timer = null;
    _setState(
      JourneyWatchState(
        status: JourneyWatchStatus.departed,
        target: target,
        currentEstimateMinutes: estimate,
        driftMinutes: drift,
      ),
    );
  }

  void _recordAlertOutcome(_AlertOutcome outcome) {
    if (_lastAlertOutcome == outcome) {
      _alertStreak++;
    } else {
      _lastAlertOutcome = outcome;
      _alertStreak = 1;
    }
  }

  void _resetAlertStreak() {
    _lastAlertOutcome = null;
    _alertStreak = 0;
  }

  String _delayedReplanText(
    JourneyWatchState current,
    JourneyWatchTarget target,
  ) {
    final estimate = current.currentEstimateMinutes!;
    final drift = current.driftMinutes!.abs();
    return 'LIVE UPDATE from the live departures feed: the '
        '${target.lineLabel} from ${target.stationName} scheduled at '
        '${target.originalDepart} is now estimated in $estimate min (about '
        '+$drift min late). Replan my trip from ${target.journeyFrom} to '
        '${target.journeyTo} leaving now; keep 1-3 best options.';
  }

  String _missingReplanText(JourneyWatchTarget target) {
    return 'LIVE UPDATE from the live departures feed: the '
        '${target.lineLabel} from ${target.stationName} scheduled at '
        '${target.originalDepart} no longer appears on the live board. '
        'Replan my trip from ${target.journeyFrom} to ${target.journeyTo} '
        'leaving now; keep 1-3 best options.';
  }

  void _setState(JourneyWatchState next) {
    if (_disposed) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _watchGeneration++;
    _timer?.cancel();
    _timer = null;
    super.dispose();
  }
}

enum _AlertOutcome { delayed, missing }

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
