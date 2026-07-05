import 'dart:async';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:flutter/foundation.dart';

enum DirectionsRequestStatus { loading, loaded, error }

/// One mode's fetch state inside the directions card.
class DirectionsRequestState {
  const DirectionsRequestState.loading()
    : status = DirectionsRequestStatus.loading,
      route = null,
      message = null;

  const DirectionsRequestState.loaded(DirectionsRoute this.route)
    : status = DirectionsRequestStatus.loaded,
      message = null;

  const DirectionsRequestState.error(String this.message)
    : status = DirectionsRequestStatus.error,
      route = null;

  final DirectionsRequestStatus status;
  final DirectionsRoute? route;
  final String? message;
}

/// The open directions session: destination, chosen travel mode, and each
/// mode's fetch state. Null [origin] means no location fix existed when the
/// card opened.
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
  }) {
    return DirectionsState(
      destination: destination,
      selectedMode: selectedMode ?? this.selectedMode,
      requests: requests ?? this.requests,
      origin: origin,
    );
  }
}

/// Drives the tap-a-place directions flow: fetches Walk/Drive/Transit routes
/// in parallel from the user's fix, briefly caches them per
/// origin+destination+mode, and publishes the selected mode's geometry as a
/// [MapRouteOverlay].
///
/// Deliberately deterministic — this never goes through the GenUI pipeline.
class DirectionsController extends ValueNotifier<DirectionsState?> {
  DirectionsController({
    required this.location,
    DirectionsClient? client,
    DateTime Function()? currentTime,
  }) : _client = client ?? GoogleDirectionsClient(),
       _ownsClient = client == null,
       _currentTime = currentTime ?? DateTime.now,
       super(null) {
    location.addListener(_onLocationChanged);
  }

  /// The user's fix; directions originate from it.
  final ValueListenable<LocationSnapshot> location;
  final DirectionsClient _client;
  final bool _ownsClient;
  final DateTime Function() _currentTime;

  /// The selected mode's route geometry, for the map.
  final ValueNotifier<MapRouteOverlay?> routeOverlay =
      ValueNotifier<MapRouteOverlay?>(null);

  /// Bumped on every open/close so stale fetch results are dropped.
  int _generation = 0;

  /// Routes are only briefly reusable: transit legs are schedule-dependent,
  /// drive durations are traffic-aware, and the ~100 m origin rounding in
  /// [_cacheKeyFor] means a moving user leaves the cached start point behind.
  /// The TTL bounds all three kinds of staleness.
  static const _cacheTtl = Duration(minutes: 2);
  final _routeCache = <String, _CachedRoute>{};

  bool get isOpen => value != null;

  void open(DirectionsPlace destination) {
    _generation++;
    routeOverlay.value = null;
    final origin = location.value.fix?.coordinate;
    if (origin == null) {
      // The card shows an enable-location prompt; a fix arriving later
      // re-opens automatically (see _onLocationChanged).
      value = DirectionsState(
        destination: destination,
        selectedMode: DirectionsTravelMode.transit,
        requests: const {},
      );
      return;
    }

    value = DirectionsState(
      destination: destination,
      selectedMode: DirectionsTravelMode.transit,
      origin: origin,
      requests: {
        for (final mode in DirectionsTravelMode.values)
          mode: const DirectionsRequestState.loading(),
      },
    );
    for (final mode in DirectionsTravelMode.values) {
      unawaited(
        _fetch(
          mode,
          origin: origin,
          destination: destination,
          generation: _generation,
        ),
      );
    }
  }

  void selectMode(DirectionsTravelMode mode) {
    final state = value;
    if (state == null || state.selectedMode == mode) return;
    value = state.copyWith(selectedMode: mode);
    _syncOverlay();
  }

  Future<void> retry(DirectionsTravelMode mode) async {
    final state = value;
    final origin = state?.origin;
    if (state == null || origin == null) return;
    value = state.copyWith(
      requests: {
        ...state.requests,
        mode: const DirectionsRequestState.loading(),
      },
    );
    await _fetch(
      mode,
      origin: origin,
      destination: state.destination,
      generation: _generation,
    );
  }

  void close() {
    _generation++;
    value = null;
    routeOverlay.value = null;
  }

  Future<void> _fetch(
    DirectionsTravelMode mode, {
    required LocationCoordinate origin,
    required DirectionsPlace destination,
    required int generation,
  }) async {
    final cacheKey = _cacheKeyFor(origin, destination, mode);
    final cached = _routeCache[cacheKey];
    if (cached != null && !_isExpired(cached, _currentTime())) {
      _applyResult(
        mode,
        DirectionsRequestState.loaded(cached.route),
        generation,
      );
      return;
    }

    try {
      final route = await _client.fetchRoute(
        origin: origin,
        destination: destination.coordinate,
        mode: mode,
        departureTime: mode == DirectionsTravelMode.transit
            ? _currentTime()
            : null,
      );
      final now = _currentTime();
      _routeCache.removeWhere((_, entry) => _isExpired(entry, now));
      _routeCache[cacheKey] = _CachedRoute(route, now);
      _applyResult(mode, DirectionsRequestState.loaded(route), generation);
    } on Exception catch (error) {
      _applyResult(
        mode,
        DirectionsRequestState.error(_messageFor(error)),
        generation,
      );
    }
  }

  void _applyResult(
    DirectionsTravelMode mode,
    DirectionsRequestState result,
    int generation,
  ) {
    if (generation != _generation) return;
    final state = value;
    if (state == null) return;
    value = state.copyWith(requests: {...state.requests, mode: result});
    _syncOverlay();
  }

  void _syncOverlay() {
    final state = value;
    final origin = state?.origin;
    final route = state?.selectedRequest?.route;
    if (state == null || origin == null || route == null) {
      routeOverlay.value = null;
      return;
    }
    routeOverlay.value = buildDirectionsRouteOverlay(
      route,
      origin: origin,
      destination: state.destination,
    );
  }

  /// A card opened without a fix starts its fetches as soon as one arrives.
  void _onLocationChanged() {
    final state = value;
    if (state == null || state.origin != null) return;
    if (location.value.fix == null) return;
    open(state.destination);
  }

  String _cacheKeyFor(
    LocationCoordinate origin,
    DirectionsPlace destination,
    DirectionsTravelMode mode,
  ) {
    // Origin rounds to ~100 m so a drifting fix still hits the cache.
    return '${origin.latitude.toStringAsFixed(3)},'
        '${origin.longitude.toStringAsFixed(3)}>'
        '${destination.coordinate.latitude.toStringAsFixed(5)},'
        '${destination.coordinate.longitude.toStringAsFixed(5)}:'
        '${mode.name}';
  }

  bool _isExpired(_CachedRoute entry, DateTime now) =>
      now.difference(entry.fetchedAt) >= _cacheTtl;

  String _messageFor(Exception error) {
    if (error is GoogleDirectionsException) return error.message;
    return 'Could not load directions.';
  }

  @override
  void dispose() {
    location.removeListener(_onLocationChanged);
    if (_ownsClient) _client.close();
    routeOverlay.dispose();
    super.dispose();
  }
}

class _CachedRoute {
  const _CachedRoute(this.route, this.fetchedAt);

  final DirectionsRoute route;
  final DateTime fetchedAt;
}
