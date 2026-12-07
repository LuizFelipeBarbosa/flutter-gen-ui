import 'dart:math' as math;

class LocationCoordinate {
  const LocationCoordinate({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  double distanceTo(LocationCoordinate other) =>
      distanceMetersBetween(this, other);
}

double distanceMetersBetween(LocationCoordinate a, LocationCoordinate b) {
  const earthRadiusMeters = 6371008.8;
  final lat1 = _rad(a.latitude);
  final lat2 = _rad(b.latitude);
  final dLat = _rad(b.latitude - a.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final rawH =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1) * math.cos(lat2) * math.sin(dLon / 2) * math.sin(dLon / 2);
  final h = rawH.clamp(0.0, 1.0);
  return earthRadiusMeters * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
}

String formatDistanceMeters(double meters) => meters < 1000
    ? '${meters.round()} m'
    : '${(meters / 1000).toStringAsFixed(1)} km';

double _rad(double degrees) => degrees * math.pi / 180;
