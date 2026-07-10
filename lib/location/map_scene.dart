import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// Pure scene geometry for `GoogleMapBackground`: pins, polylines, circles,
/// and the camera-target decision, kept free of widget state so each slice
/// can be recomputed only when its source listenable changes (and unit
/// tested — widget tests cannot build a real `GoogleMap`).

/// A map marker before rasterized-icon resolution.
class MapPin {
  const MapPin({
    required this.id,
    required this.position,
    required this.title,
    required this.spec,
    required this.zIndexInt,
    this.subtitle,
    this.onTap,
  });

  final String id;
  final LatLng position;
  final String title;
  final String? subtitle;
  final MapPinSpec spec;
  final int zIndexInt;
  final VoidCallback? onTap;
}

/// Where the camera should sit, with a [signature] used to de-duplicate
/// repeated schedule/apply calls for the same target.
class MapCameraTarget {
  const MapCameraTarget({
    required this.center,
    required this.zoom,
    required this.signature,
    this.bounds,
    this.latLngOnly = false,
  });

  factory MapCameraTarget.fromPoints({
    required List<LatLng> points,
    required double fallbackZoom,
    required String signature,
  }) {
    if (points.length == 1) {
      return MapCameraTarget(
        center: points.single,
        zoom: fallbackZoom,
        signature: signature,
      );
    }

    return MapCameraTarget(
      center: _centerFor(points),
      zoom: fallbackZoom,
      signature: signature,
      bounds: _boundsFor(points),
    );
  }

  final LatLng center;
  final double zoom;
  final String signature;
  final LatLngBounds? bounds;

  /// Pan without changing zoom (follow mode), so the user's pinch-zoom
  /// level persists while the camera tracks them.
  final bool latLngOnly;
}

/// The camera decision plus the focus nonce it consumed, if any; the caller
/// owns the consumed-id state so this function stays pure.
typedef MapCameraDecision = ({MapCameraTarget target, int? consumedFocusId});

/// Camera priority: a fresh focus request beats everything once; then
/// follow > route framing > search results > the user fix > [fallbackCenter].
MapCameraDecision mapCameraTargetFor({
  required LocationSnapshot snapshot,
  required List<MapPlaceMarker> placeMarkers,
  required bool isFollowing,
  required int lastConsumedFocusId,
  required LatLng fallbackCenter,
  MapRouteOverlay? overlay,
  MapFocusRequest? focus,
}) {
  // A fresh focus request (its id is a nonce) beats every passive target
  // once; afterwards the passive priority order resumes.
  if (focus != null && focus.id != lastConsumedFocusId) {
    return (
      target: MapCameraTarget(
        center: latLngFor(focus.target),
        zoom: focus.zoom,
        signature: 'focus:${focus.id}',
      ),
      consumedFocusId: focus.id,
    );
  }

  // Follow mode tracks every fix, keeping whatever zoom the user set
  // (latLngOnly), and outranks route/place framing so they don't fight
  // the moving camera.
  final followCoordinate = isFollowing ? snapshot.fix?.coordinate : null;
  if (followCoordinate != null) {
    final center = latLngFor(followCoordinate);
    return (
      target: MapCameraTarget(
        center: center,
        zoom: 15,
        latLngOnly: true,
        signature:
            'follow:${center.latitude.toStringAsFixed(5)},'
            '${center.longitude.toStringAsFixed(5)}',
      ),
      consumedFocusId: null,
    );
  }

  final routePoints = mapRoutePointsFor(overlay);
  if (routePoints.isNotEmpty) {
    return (
      target: MapCameraTarget.fromPoints(
        points: routePoints,
        fallbackZoom: 10.8,
        signature: 'route:${overlay?.id}:${_pointsSignature(routePoints)}',
      ),
      consumedFocusId: null,
    );
  }

  final searchResultPoints = [
    for (final marker in placeMarkers)
      if (marker.kind == MapPlaceMarkerKind.searchResult)
        latLngFor(marker.coordinate),
  ];
  if (searchResultPoints.isNotEmpty) {
    return (
      target: MapCameraTarget.fromPoints(
        points: searchResultPoints,
        fallbackZoom: 14,
        signature: 'places:${_pointsSignature(searchResultPoints)}',
      ),
      consumedFocusId: null,
    );
  }

  final coordinate = snapshot.fix?.coordinate;
  if (coordinate == null) {
    return (
      target: MapCameraTarget(
        center: fallbackCenter,
        zoom: 10,
        signature: 'bay-area',
      ),
      consumedFocusId: null,
    );
  }

  final center = latLngFor(coordinate);
  return (
    target: MapCameraTarget(
      center: center,
      zoom: 14.2,
      signature:
          'location:${center.latitude.toStringAsFixed(4)},'
          '${center.longitude.toStringAsFixed(4)}',
    ),
    consumedFocusId: null,
  );
}

/// The user-location pin, or empty while there is no fix.
List<MapPin> mapLocationPinsFor(LocationSnapshot snapshot) {
  final fix = snapshot.fix;
  if (fix == null) return const [];

  return [
    MapPin(
      id: 'user-location',
      position: latLngFor(fix.coordinate),
      title: 'Current location',
      spec: MapPinSpec(
        MapPinKind.userDot,
        headingBucket: _headingBucketFor(fix),
      ),
      zIndexInt: 4,
    ),
  ];
}

/// The user-dot heading wedge only appears while genuinely moving with a
/// usable heading; web and simulators report 0/-1/NaN headings while
/// stationary, which would pin the wedge in a wrong direction.
int? _headingBucketFor(UserLocationFix fix) {
  final heading = fix.headingDegrees;
  final speed = fix.speedMetersPerSecond ?? 0;
  if (heading == null || heading.isNaN || heading < 0 || speed <= 0.5) {
    return null;
  }
  return ((heading % 360) / 15).round() % 24;
}

/// One translucent accuracy ring under the user dot. Coarse fixes
/// (> 250 m, common on web) are suppressed so the map is not swallowed by
/// a screen-sized blob.
Set<Circle> mapCirclesFor(LocationSnapshot snapshot) {
  final fix = snapshot.fix;
  if (fix == null) return const {};

  final radius = fix.accuracyMeters;
  if (!radius.isFinite || radius <= 0 || radius > 250) return const {};

  return {
    Circle(
      circleId: const CircleId('user-accuracy'),
      center: latLngFor(fix.coordinate),
      radius: radius,
      fillColor: BayHopColors.aiBlue.withValues(alpha: 0.08),
      strokeColor: BayHopColors.aiBlue.withValues(alpha: 0.25),
      strokeWidth: 1,
    ),
  };
}

/// Origin/destination/transfer pins for the active route overlay.
List<MapPin> mapRoutePinsFor(MapRouteOverlay overlay) {
  return [
    for (var index = 0; index < overlay.markers.length; index++)
      MapPin(
        id: 'route-${overlay.id}-$index',
        position: latLngFor(overlay.markers[index].coordinate),
        title: overlay.markers[index].label,
        spec: _routePinSpecFor(overlay.markers[index]),
        zIndexInt: 5,
      ),
  ];
}

MapPinSpec _routePinSpecFor(MapRouteMarker marker) {
  return switch (marker.kind) {
    MapRouteMarkerKind.origin => const MapPinSpec(MapPinKind.origin),
    MapRouteMarkerKind.destination => const MapPinSpec(
      MapPinKind.destination,
    ),
    MapRouteMarkerKind.transfer || MapRouteMarkerKind.stop => MapPinSpec(
      MapPinKind.transfer,
      ringColor: marker.color,
    ),
  };
}

/// Search-result, saved-itinerary, and model-annotation pins.
List<MapPin> mapPlacePinsFor(
  List<MapPlaceMarker> markers, {
  void Function(MapPlaceMarker marker)? onPlaceMarkerTap,
}) {
  return [
    for (final marker in markers)
      MapPin(
        id: 'place-${marker.kind.name}-${marker.id}',
        position: latLngFor(marker.coordinate),
        title: marker.sequence == null
            ? marker.label
            : '${marker.sequence}. ${marker.label}',
        subtitle: marker.subtitle,
        spec: switch (marker.kind) {
          MapPlaceMarkerKind.savedItinerary => MapPinSpec(
            MapPinKind.itineraryStop,
            sequence: marker.sequence ?? 0,
          ),
          MapPlaceMarkerKind.modelAnnotation => const MapPinSpec(
            MapPinKind.modelAnnotation,
          ),
          MapPlaceMarkerKind.searchResult => const MapPinSpec(
            MapPinKind.searchResult,
          ),
        },
        zIndexInt: switch (marker.kind) {
          MapPlaceMarkerKind.modelAnnotation => 2,
          MapPlaceMarkerKind.savedItinerary => 3,
          MapPlaceMarkerKind.searchResult => 6,
        },
        onTap: onPlaceMarkerTap == null ? null : () => onPlaceMarkerTap(marker),
      ),
  ];
}

/// Halo + colored line pair per route segment; dashed segments dash both.
Set<Polyline> mapPolylinesFor(MapRouteOverlay? overlay) {
  if (overlay == null) return const {};

  final polylines = <Polyline>{};
  for (var index = 0; index < overlay.segments.length; index++) {
    final segment = overlay.segments[index];
    if (segment.points.length < 2) continue;

    final points = [
      for (final point in segment.points) latLngFor(point),
    ];
    final patterns = segment.dashed
        ? [PatternItem.dash(20), PatternItem.gap(14)]
        : const <PatternItem>[];

    polylines
      ..add(
        Polyline(
          polylineId: PolylineId('route-${overlay.id}-$index-halo'),
          points: points,
          color: const Color(0xEFFFFFFF),
          width: segment.dashed ? 8 : 9,
          patterns: patterns,
          zIndex: 1,
        ),
      )
      ..add(
        Polyline(
          polylineId: PolylineId('route-${overlay.id}-$index'),
          points: points,
          color: segment.color,
          width: segment.dashed ? 4 : 5,
          patterns: patterns,
          zIndex: 2,
        ),
      );
  }

  return polylines;
}

/// Every coordinate of the overlay, for camera framing.
List<LatLng> mapRoutePointsFor(MapRouteOverlay? overlay) {
  if (overlay == null) return const [];
  return [
    for (final coordinate in overlay.coordinates) latLngFor(coordinate),
  ];
}

/// Converts an app coordinate into the plugin's [LatLng].
LatLng latLngFor(LocationCoordinate coordinate) {
  return LatLng(coordinate.latitude, coordinate.longitude);
}

LatLng _centerFor(List<LatLng> points) {
  final bounds = _boundsFor(points);
  return LatLng(
    (bounds.southwest.latitude + bounds.northeast.latitude) / 2,
    (bounds.southwest.longitude + bounds.northeast.longitude) / 2,
  );
}

LatLngBounds _boundsFor(List<LatLng> points) {
  final latitudes = points.map((point) => point.latitude);
  final longitudes = points.map((point) => point.longitude);
  return LatLngBounds(
    southwest: LatLng(
      latitudes.reduce(math.min),
      longitudes.reduce(math.min),
    ),
    northeast: LatLng(
      latitudes.reduce(math.max),
      longitudes.reduce(math.max),
    ),
  );
}

String _pointsSignature(List<LatLng> points) {
  final latitudes = points.map((point) => point.latitude);
  final longitudes = points.map((point) => point.longitude);
  return [
    points.length,
    latitudes.reduce(math.min).toStringAsFixed(4),
    latitudes.reduce(math.max).toStringAsFixed(4),
    longitudes.reduce(math.min).toStringAsFixed(4),
    longitudes.reduce(math.max).toStringAsFixed(4),
  ].join(',');
}
