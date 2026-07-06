import 'package:bayhop/location/location_point.dart';

enum DirectionsTravelMode {
  walk('WALK'),
  drive('DRIVE'),
  transit('TRANSIT');

  const DirectionsTravelMode(this.apiValue);

  final String apiValue;
}

/// The place the user is getting directions to.
class DirectionsPlace {
  const DirectionsPlace({
    required this.label,
    required this.coordinate,
    this.subtitle,
  });

  final String label;
  final String? subtitle;
  final LocationCoordinate coordinate;
}

class DirectionsRoute {
  const DirectionsRoute({
    required this.mode,
    required this.durationMinutes,
    required this.distanceMeters,
    required this.overviewPoints,
    this.fare = '',
    this.steps = const [],
  });

  final DirectionsTravelMode mode;
  final int durationMinutes;
  final int distanceMeters;
  final String fare;

  /// Geometry-bearing steps, in travel order. Empty for walk/drive routes
  /// (their geometry lives entirely in [overviewPoints]).
  final List<DirectionsRouteStep> steps;

  /// The whole route's decoded polyline.
  final List<LocationCoordinate> overviewPoints;

  List<DirectionsRouteStep> get transitSteps => [
    for (final step in steps)
      if (step.isTransit) step,
  ];
}

class DirectionsRouteStep {
  const DirectionsRouteStep({
    required this.travelMode,
    required this.points,
    required this.durationMinutes,
    this.transitLineId = '',
    this.transitLineColorHex = '',
    this.transitLineLabel = '',
    this.transitOperatorName = '',
    this.transitHeadsign,
    this.departureStopName,
    this.arrivalStopName,
    this.departureStopLocation,
    this.arrivalStopLocation,
  });

  final String travelMode;
  final List<LocationCoordinate> points;
  final int durationMinutes;

  /// BayHop line id (see `transitLines`), '' for non-transit steps.
  final String transitLineId;

  /// Real agency line styling for regional (non-Bay-Area-branded) steps;
  /// empty when the branded palette applies.
  final String transitLineColorHex;
  final String transitLineLabel;
  final String transitOperatorName;
  final String? transitHeadsign;
  final String? departureStopName;
  final String? arrivalStopName;
  final LocationCoordinate? departureStopLocation;
  final LocationCoordinate? arrivalStopLocation;

  bool get isTransit => travelMode.toUpperCase() == 'TRANSIT';
}
