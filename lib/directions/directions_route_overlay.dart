import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';

MapRouteOverlay buildDirectionsRouteOverlay(
  DirectionsRoute route, {
  required LocationCoordinate origin,
  required DirectionsPlace destination,
  String? overlayId,
  String originLabel = 'Current location',
}) {
  final segments = switch (route.mode) {
    DirectionsTravelMode.walk => [
      MapRouteSegment(
        points: route.overviewPoints,
        color: BayHopRouteColors.walk,
        label: 'Walk',
        dashed: true,
      ),
    ],
    DirectionsTravelMode.drive => [
      MapRouteSegment(
        points: route.overviewPoints,
        color: BayHopColors.aiBlue,
        label: 'Drive',
      ),
    ],
    DirectionsTravelMode.transit => _transitSegments(route),
  };

  final transitSteps = route.mode == DirectionsTravelMode.transit
      ? route.transitSteps
      : const <DirectionsRouteStep>[];

  return MapRouteOverlay(
    id:
        overlayId ??
        'directions:${route.mode.name}:'
            '${destination.coordinate.latitude.toStringAsFixed(5)},'
            '${destination.coordinate.longitude.toStringAsFixed(5)}',
    segments: segments,
    markers: [
      MapRouteMarker(
        coordinate: origin,
        label: originLabel,
        kind: MapRouteMarkerKind.origin,
        color: BayHopRouteColors.walk,
      ),
      for (var i = 0; i < transitSteps.length - 1; i++)
        if (transitSteps[i].arrivalStopLocation case final coord?)
          MapRouteMarker(
            coordinate: coord,
            label: transitSteps[i].arrivalStopName ?? 'Transfer',
            kind: MapRouteMarkerKind.transfer,
            color: directionsStepLine(transitSteps[i + 1]).color,
          ),
      MapRouteMarker(
        coordinate: destination.coordinate,
        label: destination.label,
        kind: MapRouteMarkerKind.destination,
        color: BayHopColors.aiBlue,
      ),
    ],
  );
}

List<MapRouteSegment> _transitSegments(DirectionsRoute route) {
  final segments = <MapRouteSegment>[
    for (final step in route.steps)
      if (step.points.length >= 2)
        step.isTransit
            ? MapRouteSegment(
                points: step.points,
                color: directionsStepLine(step).color,
                label: directionsStepLine(step).label,
              )
            : MapRouteSegment(
                points: step.points,
                color: BayHopRouteColors.walk,
                label: 'Walk',
                dashed: true,
              ),
  ];
  return segments.isNotEmpty
      ? segments
      : [
          MapRouteSegment(
            points: route.overviewPoints,
            color: directionsStepLine(route.transitSteps.firstOrNull).color,
            label: 'Transit',
          ),
        ];
}

TransitLine directionsStepLine(DirectionsRouteStep? step) => step == null
    ? fallbackTransitLine
    : resolvedLineFor(
        id: step.transitLineId,
        colorHex: step.transitLineColorHex,
        label: step.transitLineLabel,
        operatorName: step.transitOperatorName,
      );
