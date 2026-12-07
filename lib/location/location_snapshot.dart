import 'package:bayhop/location/bay_area_transit_stops.dart';
import 'package:bayhop/location/location_point.dart';

enum LocationSnapshotStatus {
  idle,
  locating,
  available,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
}

class UserLocationFix {
  const UserLocationFix({
    required this.coordinate,
    required this.accuracyMeters,
    required this.timestamp,
    this.headingDegrees,
    this.speedMetersPerSecond,
  });

  final LocationCoordinate coordinate;
  final double accuracyMeters;
  final DateTime timestamp;
  final double? headingDegrees;
  final double? speedMetersPerSecond;
}

class LocationSnapshot {
  const LocationSnapshot({
    required this.status,
    required this.capturedAt,
    this.fix,
    this.nearestStop,
    this.message,
  });

  factory LocationSnapshot.idle({required DateTime capturedAt}) =>
      LocationSnapshot(
        status: LocationSnapshotStatus.idle,
        capturedAt: capturedAt,
      );

  factory LocationSnapshot.locating({required DateTime capturedAt}) =>
      LocationSnapshot(
        status: LocationSnapshotStatus.locating,
        capturedAt: capturedAt,
      );

  factory LocationSnapshot.available({
    required DateTime capturedAt,
    required UserLocationFix fix,
    required NearestTransitStop? nearestStop,
  }) => LocationSnapshot(
    status: LocationSnapshotStatus.available,
    capturedAt: capturedAt,
    fix: fix,
    nearestStop: nearestStop,
  );

  factory LocationSnapshot.serviceDisabled({required DateTime capturedAt}) =>
      LocationSnapshot(
        status: LocationSnapshotStatus.serviceDisabled,
        capturedAt: capturedAt,
        message: 'Location services are off.',
      );

  factory LocationSnapshot.permissionDenied({required DateTime capturedAt}) =>
      LocationSnapshot(
        status: LocationSnapshotStatus.permissionDenied,
        capturedAt: capturedAt,
        message: 'Location permission was denied.',
      );

  factory LocationSnapshot.permissionDeniedForever({
    required DateTime capturedAt,
  }) => LocationSnapshot(
    status: LocationSnapshotStatus.permissionDeniedForever,
    capturedAt: capturedAt,
    message: 'Location permission was permanently denied.',
  );

  factory LocationSnapshot.unavailable({
    required DateTime capturedAt,
    required String message,
  }) => LocationSnapshot(
    status: LocationSnapshotStatus.unavailable,
    capturedAt: capturedAt,
    message: message,
  );

  final LocationSnapshotStatus status;
  final DateTime capturedAt;
  final UserLocationFix? fix;
  final NearestTransitStop? nearestStop;
  final String? message;

  bool get hasLocation =>
      status == LocationSnapshotStatus.available && fix != null;

  String? get promptContext => switch (status) {
    LocationSnapshotStatus.idle => null,
    LocationSnapshotStatus.locating =>
      'User location snapshot: locating is in progress.',
    LocationSnapshotStatus.available => _availablePromptContext(),
    _ =>
      'User location snapshot: unavailable '
          "(${message ?? 'unknown'}). Do not infer the user's current "
          'station or neighborhood.',
  };

  String _availablePromptContext() {
    final f = fix;
    if (f == null) {
      return 'User location snapshot: unavailable (missing coordinates).';
    }
    final acc = f.accuracyMeters.round();
    final coord =
        '${f.coordinate.latitude.toStringAsFixed(5)}, '
        '${f.coordinate.longitude.toStringAsFixed(5)}';
    final nearest = nearestStop;
    if (nearest == null) {
      return 'User location snapshot: coordinates $coord, '
          'accuracy about $acc m, no Bay Area transit stop within 3 km '
          '— treat the user as outside the hand-tuned Bay Area coverage.';
    }
    final stop = nearest.stop;
    final bart = stop.bartAbbr == null
        ? ''
        : ', BART abbreviation ${stop.bartAbbr}';
    final code = stop.stopCode == null ? '' : ', stop code ${stop.stopCode}';
    return 'User location snapshot: nearest stop ${stop.promptLabel}, '
        '${nearest.distanceLabel} away, coordinates $coord, '
        'accuracy about $acc m$bart$code.';
  }
}
