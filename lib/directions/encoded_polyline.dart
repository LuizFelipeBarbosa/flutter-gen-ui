import 'package:bayhop/location/location_point.dart';

/// Decodes a Google encoded polyline (precision 1e-5) into coordinates.
///
/// Deliberately uses arithmetic instead of bitwise operators: on the web,
/// dart2js/DDC normalize bitwise results to unsigned 32 bits, which turns
/// negative deltas into +2^32 garbage (a longitude of -120.2 decodes as
/// 42829.47296). Doubles are exact well past these magnitudes, so plain
/// multiplication and division are both correct and web-safe.
///
/// A malformed or truncated tail ends decoding early; everything decoded up
/// to that point is returned.
List<LocationCoordinate> decodeEncodedPolyline(String encoded) {
  final points = <LocationCoordinate>[];
  var index = 0;
  var latitudeE5 = 0;
  var longitudeE5 = 0;

  int? readDelta() {
    var result = 0;
    var multiplier = 1;
    while (true) {
      if (index >= encoded.length) return null;
      final chunk = encoded.codeUnitAt(index++) - 63;
      if (chunk < 0 || chunk >= 64) return null;
      result += (chunk % 32) * multiplier;
      if (chunk < 32) break;
      if (multiplier > 34359738368) return null;
      multiplier *= 32;
    }
    // Zig-zag decode: even values are positive, odd values negative.
    return result.isOdd ? -((result + 1) ~/ 2) : result ~/ 2;
  }

  while (index < encoded.length) {
    final deltaLatitude = readDelta();
    if (deltaLatitude == null) break;
    final deltaLongitude = readDelta();
    if (deltaLongitude == null) break;
    latitudeE5 += deltaLatitude;
    longitudeE5 += deltaLongitude;
    points.add(
      LocationCoordinate(
        latitude: latitudeE5 / 1e5,
        longitude: longitudeE5 / 1e5,
      ),
    );
  }
  return points;
}
