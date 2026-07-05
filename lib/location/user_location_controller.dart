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
  Future<Position?> getLastKnownPosition() {
    if (kIsWeb) return Future.value();
    return Geolocator.getLastKnownPosition();
  }

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) {
    return Geolocator.getCurrentPosition(locationSettings: locationSettings);
  }

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) {
    return Geolocator.getPositionStream(locationSettings: locationSettings);
  }
}

class UserLocationController extends ValueNotifier<LocationSnapshot> {
  UserLocationController({
    this.gateway = const GeolocatorUserLocationGateway(),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(LocationSnapshot.idle(capturedAt: (now ?? DateTime.now)()));

  final UserLocationGateway gateway;
  final DateTime Function() _now;
  bool _isDisposed = false;
  bool _requestInFlight = false;
  Future<LocationPermission>? _pendingPermission;
  StreamSubscription<Position>? _positionSubscription;

  /// Whether a continuous position stream is currently feeding [value].
  bool get isTracking => _positionSubscription != null;

  Future<void> refresh() async {
    if (_requestInFlight) return;
    // The stream is already delivering fixes; re-entering "locating" would
    // only flash the banner over a live dot.
    if (isTracking && value.hasLocation) return;

    _requestInFlight = true;
    _setSnapshot(LocationSnapshot.locating(capturedAt: _now()));

    var emittedCachedFix = false;
    try {
      final failure = await _preflight();
      if (failure != null) {
        _setSnapshot(failure);
        return;
      }

      final cached = await gateway.getLastKnownPosition();
      if (cached != null) {
        emittedCachedFix = true;
        _setSnapshot(_snapshotFromPosition(cached));
      }

      final fresh = await gateway.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      _setSnapshot(_snapshotFromPosition(fresh));
    } on TimeoutException {
      if (!emittedCachedFix) {
        _setSnapshot(
          LocationSnapshot.unavailable(
            capturedAt: _now(),
            message: 'Location timed out.',
          ),
        );
      }
    } on Exception catch (error) {
      if (!emittedCachedFix) {
        _setSnapshot(
          LocationSnapshot.unavailable(
            capturedAt: _now(),
            message: error.toString(),
          ),
        );
      }
    } finally {
      _requestInFlight = false;
    }
  }

  /// Subscribes to the platform position stream so [value] follows the user
  /// as they move. No-op while already tracking.
  Future<void> startTracking() async {
    if (_isDisposed || isTracking) return;

    try {
      final failure = await _preflight();
      if (_isDisposed) return;
      if (failure != null) {
        _setSnapshot(failure);
        return;
      }
    } on Exception catch (error) {
      _handleTrackingError(error);
      return;
    }

    if (isTracking) return;
    _positionSubscription = gateway
        .getPositionStream(locationSettings: _trackingSettings())
        .listen(
          (position) => _setSnapshot(_snapshotFromPosition(position)),
          onError: _handleTrackingError,
        );
  }

  void stopTracking() {
    unawaited(_positionSubscription?.cancel());
    _positionSubscription = null;
  }

  /// Service + permission checks shared by [refresh] and [startTracking];
  /// returns the failure snapshot to publish, or null when clear to proceed.
  Future<LocationSnapshot?> _preflight() async {
    final servicesEnabled = await gateway.isLocationServiceEnabled();
    if (!servicesEnabled) {
      return LocationSnapshot.serviceDisabled(capturedAt: _now());
    }

    final permission = await _resolvePermission();
    if (!_isPermissionGranted(permission)) {
      return _permissionSnapshot(permission);
    }
    return null;
  }

  void _handleTrackingError(Object error) {
    if (error is LocationServiceDisabledException) {
      stopTracking();
      _setSnapshot(LocationSnapshot.serviceDisabled(capturedAt: _now()));
      return;
    }
    if (error is PermissionDeniedException) {
      stopTracking();
      _setSnapshot(LocationSnapshot.permissionDenied(capturedAt: _now()));
      return;
    }
    // A transient stream error must not clobber a good fix.
    if (!value.hasLocation) {
      _setSnapshot(
        LocationSnapshot.unavailable(
          capturedAt: _now(),
          message: error.toString(),
        ),
      );
    }
  }

  LocationSettings _trackingSettings() {
    const distanceFilterMeters = 5;
    if (kIsWeb) {
      return const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
      );
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
        intervalDuration: const Duration(seconds: 2),
      ),
      TargetPlatform.iOS || TargetPlatform.macOS => AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: true,
      ),
      _ => const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilterMeters,
      ),
    };
  }

  /// [refresh] and [startTracking] preflight concurrently at startup, but
  /// platforms reject overlapping permission prompts — so all callers share
  /// one in-flight resolution.
  Future<LocationPermission> _resolvePermission() {
    return _pendingPermission ??= _checkAndRequestPermission().whenComplete(
      () => _pendingPermission = null,
    );
  }

  Future<LocationPermission> _checkAndRequestPermission() async {
    final permission = await gateway.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      return gateway.requestPermission();
    }
    return permission;
  }

  bool _isPermissionGranted(LocationPermission permission) =>
      permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;

  LocationSnapshot _permissionSnapshot(LocationPermission permission) {
    if (permission == LocationPermission.deniedForever) {
      return LocationSnapshot.permissionDeniedForever(capturedAt: _now());
    }
    return LocationSnapshot.permissionDenied(capturedAt: _now());
  }

  LocationSnapshot _snapshotFromPosition(Position position) {
    final fix = UserLocationFix(
      coordinate: LocationCoordinate(
        latitude: position.latitude,
        longitude: position.longitude,
      ),
      accuracyMeters: position.accuracy,
      timestamp: position.timestamp,
      headingDegrees: position.heading,
      speedMetersPerSecond: position.speed,
    );

    return LocationSnapshot.available(
      capturedAt: _now(),
      fix: fix,
      nearestStop: nearestBayAreaTransitStop(fix.coordinate),
    );
  }

  void _setSnapshot(LocationSnapshot snapshot) {
    if (_isDisposed) return;
    value = snapshot;
  }

  @override
  void dispose() {
    _isDisposed = true;
    stopTracking();
    super.dispose();
  }
}
