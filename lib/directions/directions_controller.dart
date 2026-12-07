import 'dart:async';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/util/async_cache.dart';
import 'package:flutter/foundation.dart';

enum DirectionsRequestStatus { loading, loaded, error }

class DirectionsRequestState {
  const DirectionsRequestState._(this.status, {this.route, this.message});
  const DirectionsRequestState.loading() : this._(.loading);
  const DirectionsRequestState.loaded(DirectionsRoute r)
    : this._(.loaded, route: r);
  const DirectionsRequestState.error(String m) : this._(.error, message: m);
  final DirectionsRequestStatus status;
  final DirectionsRoute? route;
  final String? message;
}

class DirectionsState {
  const DirectionsState({
    required this.destination,
    required this.selectedMode,
    required this.requests,
    this.origin,
  });
  final DirectionsPlace destination;
  final DirectionsTravelMode selectedMode;
  final Map<DirectionsTravelMode, DirectionsRequestState> requests;
  final LocationCoordinate? origin;
  DirectionsRequestState? get selectedRequest => requests[selectedMode];
  DirectionsState copyWith({
    DirectionsTravelMode? selectedMode,
    Map<DirectionsTravelMode, DirectionsRequestState>? requests,
  }) => .new(
    destination: destination,
    selectedMode: selectedMode ?? this.selectedMode,
    requests: requests ?? this.requests,
    origin: origin,
  );
}

class DirectionsController extends ValueNotifier<DirectionsState?> {
  DirectionsController({
    required this.location,
    DirectionsClient? client,
    DateTime Function()? currentTime,
  }) : _client = client ?? GoogleDirectionsClient(),
       _ownsClient = client == null,
       _now = currentTime ?? DateTime.now,
       super(null) {
    location.addListener(_onLoc);
  }
  final ValueListenable<LocationSnapshot> location;
  final DirectionsClient _client;
  final bool _ownsClient;
  final DateTime Function() _now;
  final routeOverlay = ValueNotifier<MapRouteOverlay?>(null);
  int _generation = 0;
  final Map<DirectionsTravelMode, int> _modeSeq = {};
  bool _isDisposed = false;
  late final _cache = KeyedAsyncCache<DirectionsRoute>(
    ttl: const Duration(minutes: 2),
    maxEntries: 48,
    now: _now,
  );
  bool get isOpen => value != null;
  void open(DirectionsPlace destination) {
    final g = ++_generation;
    routeOverlay.value = null;
    final o = location.value.fix?.coordinate;
    final s = value = DirectionsState(
      destination: destination,
      selectedMode: .transit,
      origin: o,
      requests: o == null
          ? const {}
          : {for (final m in DirectionsTravelMode.values) m: const .loading()},
    );
    if (o == null) return;
    for (final m in DirectionsTravelMode.values) {
      unawaited(_fetch(m, s, g));
    }
  }

  void selectMode(DirectionsTravelMode mode) {
    final s = value;
    if (s == null || s.selectedMode == mode) return;
    value = s.copyWith(selectedMode: mode);
    _sync();
  }

  Future<void> retry(DirectionsTravelMode mode) async {
    final s = value;
    if (s == null || s.origin == null) return;
    _cache.invalidate(_key(s, mode));
    value = s.copyWith(requests: {...s.requests, mode: const .loading()});
    await _fetch(mode, s, _generation);
  }

  void close() {
    _generation++;
    value = routeOverlay.value = null;
  }

  Future<void> _fetch(DirectionsTravelMode m, DirectionsState s, int g) async {
    final seq = (_modeSeq[m] ?? 0) + 1;
    _modeSeq[m] = seq;
    DirectionsRequestState res;
    try {
      final r = await _cache.fetch(
        _key(s, m),
        () => _client.fetchRoute(
          origin: s.origin!,
          destination: s.destination.coordinate,
          mode: m,
          departureTime: m == .transit ? _now() : null,
        ),
      );
      res = .loaded(r);
    } on Object catch (e) {
      res = .error(
        e is GoogleDirectionsException
            ? e.message
            : 'Could not load directions.',
      );
    }
    if (_isDisposed ||
        g != _generation ||
        _modeSeq[m] != seq ||
        value == null) {
      return;
    }
    value = value!.copyWith(requests: {...value!.requests, m: res});
    if (m == value!.selectedMode) _sync();
  }

  void _sync() {
    if (_isDisposed) return;
    final s = value;
    final r = s?.selectedRequest?.route;
    routeOverlay.value = s == null || s.origin == null || r == null
        ? null
        : buildDirectionsRouteOverlay(
            r,
            origin: s.origin!,
            destination: s.destination,
          );
  }

  void _onLoc() {
    final s = value;
    if (!_isDisposed &&
        s != null &&
        s.origin == null &&
        location.value.fix != null) {
      open(s.destination);
    }
  }

  String _key(DirectionsState s, DirectionsTravelMode m) =>
      '${s.origin!.latitude.toStringAsFixed(3)},'
      '${s.origin!.longitude.toStringAsFixed(3)}>'
      '${s.destination.coordinate.latitude.toStringAsFixed(5)},'
      '${s.destination.coordinate.longitude.toStringAsFixed(5)}:${m.name}';
  @override
  void dispose() {
    _isDisposed = true;
    _generation++;
    location.removeListener(_onLoc);
    if (_ownsClient) _client.close();
    routeOverlay.dispose();
    super.dispose();
  }
}
