import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';

/// Builds the map overlay for a fetched directions route: dashed grey for
/// walking, solid BayHop blue for driving, and per-step line colors (with
/// transfer markers) for transit.
MapRouteOverlay buildDirectionsRouteOverlay(
  DirectionsRoute route, {
  required LocationCoordinate origin,
  required DirectionsPlace destination,
  String? overlayId,
  String originLabel = 'Current location',
}) {
  final segments = <MapRouteSegment>[];
  final markers = <MapRouteMarker>[
    MapRouteMarker(
      coordinate: origin,
      label: originLabel,
      kind: MapRouteMarkerKind.origin,
      color: BayHopRouteColors.walk,
    ),
  ];

  switch (route.mode) {
    case DirectionsTravelMode.walk:
      segments.add(
        MapRouteSegment(
          points: route.overviewPoints,
          color: BayHopRouteColors.walk,
          label: 'Walk',
          dashed: true,
        ),
      );
    case DirectionsTravelMode.drive:
      segments.add(
        MapRouteSegment(
          points: route.overviewPoints,
          color: BayHopColors.aiBlue,
          label: 'Drive',
        ),
      );
    case DirectionsTravelMode.transit:
      segments.addAll(_transitSegments(route));
      markers.addAll(_transferMarkers(route));
  }

  markers.add(
    MapRouteMarker(
      coordinate: destination.coordinate,
      label: destination.label,
      kind: MapRouteMarkerKind.destination,
      color: BayHopColors.aiBlue,
    ),
  );

  return MapRouteOverlay(
    id:
        overlayId ??
        'directions:${route.mode.name}:'
            '${destination.coordinate.latitude.toStringAsFixed(5)},'
            '${destination.coordinate.longitude.toStringAsFixed(5)}',
    segments: segments,
    markers: markers,
  );
}

List<MapRouteSegment> _transitSegments(DirectionsRoute route) {
  final segments = <MapRouteSegment>[
    for (final step in route.steps)
      if (step.points.length >= 2)
        if (step.isTransit)
          MapRouteSegment(
            points: step.points,
            color: directionsStepLine(step).color,
            label: directionsStepLine(step).label,
          )
        else
          MapRouteSegment(
            points: step.points,
            color: BayHopRouteColors.walk,
            label: 'Walk',
            dashed: true,
          ),
  ];
  if (segments.isNotEmpty) return segments;

  // Steps without usable geometry: fall back to the whole-route polyline.
  return [
    MapRouteSegment(
      points: route.overviewPoints,
      color: directionsStepLine(route.transitSteps.firstOrNull).color,
      label: 'Transit',
    ),
  ];
}

List<MapRouteMarker> _transferMarkers(DirectionsRoute route) {
  final transitSteps = route.transitSteps;
  return [
    for (var index = 0; index < transitSteps.length - 1; index++)
      if (transitSteps[index].arrivalStopLocation case final coordinate?)
        MapRouteMarker(
          coordinate: coordinate,
          label: transitSteps[index].arrivalStopName ?? 'Transfer',
          kind: MapRouteMarkerKind.transfer,
          color: directionsStepLine(transitSteps[index + 1]).color,
        ),
  ];
}

/// Renderable line for a directions transit step: branded Bay Area palette
/// when the id matches, real agency styling for regional steps.
TransitLine directionsStepLine(DirectionsRouteStep? step) {
  if (step == null) return fallbackTransitLine;
  return resolvedLineFor(
    id: step.transitLineId,
    colorHex: step.transitLineColorHex,
    label: step.transitLineLabel,
    operatorName: step.transitOperatorName,
  );
}
