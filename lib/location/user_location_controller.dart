import 'dart:async';

import 'package:bayhop/location/bay_area_transit_stops.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

abstract class UserLocationGateway {
  Future<bool> isLocationServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Future<Position?> getLastKnownPosition();
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  });
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  });
}

class GeolocatorUserLocationGateway implements UserLocationGateway {
  const GeolocatorUserLocationGateway();
  @override
  Future<bool> isLocationServiceEnabled() =>
      Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  @override
  Future<Position?> getLastKnownPosition() =>
      kIsWeb ? Future.value() : Geolocator.getLastKnownPosition();
  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) => Geolocator.getCurrentPosition(locationSettings: locationSettings);
  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) => Geolocator.getPositionStream(locationSettings: locationSettings);
}

class UserLocationController extends ValueNotifier<LocationSnapshot> {
  UserLocationController({
    this.gateway = const GeolocatorUserLocationGateway(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(.idle(capturedAt: (now ?? DateTime.now)()));
  static const _t10 = Duration(seconds: 10);
  final UserLocationGateway gateway;
  final DateTime Function() _now;
  bool _disposed = false;
  bool _busy = false;
  int _trackingToken = 0;
  int _fixGeneration = 0;
  Future<LocationPermission>? _perm;
  StreamSubscription<Position>? _sub;
  bool get isTracking => _sub != null;
  Future<void> refresh() async {
    if (_busy || (isTracking && value.hasLocation)) return;
    _busy = true;
    final gen = _fixGeneration;
    final prior = value.hasLocation ? value : null;
    _set(.locating(capturedAt: _now()));
    var emitted = false;
    try {
      if (await _preflight() case final fail?) return _set(fail);
      Position? cached;
      try {
        cached = await gateway.getLastKnownPosition();
      } on Object {
        cached = null;
      }
      if (cached != null && _fixGeneration == gen) {
        emitted = true;
        _set(_fromPos(cached));
      }
      final fresh = await gateway.getCurrentPosition(
        locationSettings: const .new(accuracy: .high, timeLimit: _t10),
      );
      if (_fixGeneration == gen) _set(_fromPos(fresh));
    } on PermissionDeniedException {
      if (_fixGeneration == gen) _set(.permissionDenied(capturedAt: _now()));
    } on LocationServiceDisabledException {
      if (_fixGeneration == gen) _set(.serviceDisabled(capturedAt: _now()));
    } on Object catch (e) {
      if (!emitted && _fixGeneration == gen) {
        if (prior != null) {
          _set(prior);
        } else {
          _unavail(e is TimeoutException ? 'Location timed out.' : '$e');
        }
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> startTracking() async {
    if (_disposed || isTracking) return;
    final token = ++_trackingToken;
    try {
      final fail = await _preflight();
      if (_disposed || token != _trackingToken || isTracking) return;
      if (fail != null) return _set(fail);
      _sub = gateway
          .getPositionStream(locationSettings: _trackingSettings())
          .listen(
            (p) {
              _fixGeneration++;
              _set(_fromPos(p));
            },
            onError: _onError,
            onDone: () => _sub = null,
          );
    } on Object catch (e) {
      if (!_disposed && token == _trackingToken) _onError(e);
    }
  }

  void stopTracking() {
    _trackingToken++;
    unawaited(_sub?.cancel());
    _sub = null;
  }

  Future<LocationSnapshot?> _preflight() async {
    if (!await gateway.isLocationServiceEnabled()) {
      return .serviceDisabled(capturedAt: _now());
    }
    return switch (await _resolvePermission()) {
      .whileInUse || .always => null,
      .deniedForever => .permissionDeniedForever(capturedAt: _now()),
      _ => .permissionDenied(capturedAt: _now()),
    };
  }

  void _onError(Object e) {
    if (e is LocationServiceDisabledException ||
        e is PermissionDeniedException) {
      stopTracking();
      _set(
        e is PermissionDeniedException
            ? .permissionDenied(capturedAt: _now())
            : .serviceDisabled(capturedAt: _now()),
      );
    } else if (!value.hasLocation) {
      _unavail('$e');
    }
  }

  Future<LocationPermission> _resolvePermission() => _perm ??= () async {
    final p = await gateway.checkPermission();
    return p == .denied || p == .unableToDetermine
        ? await gateway.requestPermission()
        : p;
  }().whenComplete(() => _perm = null);
  LocationSnapshot _fromPos(Position p) {
    final c = LocationCoordinate(latitude: p.latitude, longitude: p.longitude);
    return .available(
      capturedAt: _now(),
      fix: .new(
        coordinate: c,
        accuracyMeters: p.accuracy,
        timestamp: p.timestamp,
        headingDegrees: p.heading,
        speedMetersPerSecond: p.speed,
      ),
      nearestStop: nearestBayAreaTransitStop(c),
    );
  }

  void _unavail(String msg) =>
      _set(.unavailable(capturedAt: _now(), message: msg));
  void _set(LocationSnapshot s) {
    if (!_disposed) value = s;
  }

  @override
  void dispose() {
    _disposed = true;
    stopTracking();
    super.dispose();
  }
}

const _baseTrack = LocationSettings(accuracy: .high, distanceFilter: 5);
LocationSettings _trackingSettings() => kIsWeb
    ? _baseTrack
    : switch (defaultTargetPlatform) {
        .android => AndroidSettings(
          accuracy: .high,
          distanceFilter: 5,
          intervalDuration: const Duration(seconds: 2),
        ),
        .iOS || .macOS => AppleSettings(
          accuracy: .high,
          distanceFilter: 5,
          activityType: .otherNavigation,
          pauseLocationUpdatesAutomatically: true,
        ),
        _ => _baseTrack,
      };
