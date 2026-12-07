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
    final p = points;
    if (p.length == 1) {
      return .new(center: p.single, zoom: fallbackZoom, signature: signature);
    }
    final (a, b, c, d) = _extents(p);
    return .new(
      center: LatLng((a + b) / 2, (c + d) / 2),
      zoom: fallbackZoom,
      signature: signature,
      bounds: LatLngBounds(southwest: LatLng(a, c), northeast: LatLng(b, d)),
    );
  }
  final LatLng center;
  final double zoom;
  final String signature;
  final LatLngBounds? bounds;
  final bool latLngOnly;
}

typedef MapCameraDecision = ({MapCameraTarget target, int? consumedFocusId});

MapCameraDecision mapCameraTargetFor({
  required LocationSnapshot snapshot,
  required List<MapPlaceMarker> placeMarkers,
  required bool isFollowing,
  required int lastConsumedFocusId,
  required LatLng fallbackCenter,
  MapRouteOverlay? overlay,
  MapFocusRequest? focus,
}) {
  if (focus case final f? when f.id != lastConsumedFocusId) {
    return _d(latLngFor(f.target), f.zoom, 'focus:${f.id}', false, f.id);
  }
  if (isFollowing && snapshot.fix != null) {
    final c = latLngFor(snapshot.fix!.coordinate);
    return _d(c, 15, 'follow:${_ll(c, 5)}', true);
  }
  final rPts = mapRoutePointsFor(overlay);
  if (rPts.isNotEmpty) {
    return _p(rPts, 10.8, 'route:${overlay?.id}:${_sig(rPts)}');
  }
  final sPts = [
    for (final m in placeMarkers)
      if (m.kind == .searchResult) latLngFor(m.coordinate),
  ];
  if (sPts.isNotEmpty) return _p(sPts, 14, 'places:${_sig(sPts)}');
  final coord = snapshot.fix?.coordinate;
  if (coord == null) return _d(fallbackCenter, 10, 'bay-area');
  final c = latLngFor(coord);
  return _d(c, 14.2, 'location:${_ll(c, 4)}');
}

List<MapPin> mapLocationPinsFor(LocationSnapshot s) => [
  if (s.fix case final f?)
    MapPin(
      id: 'user-location',
      position: latLngFor(f.coordinate),
      title: 'Current location',
      spec: .new(.userDot, headingBucket: _heading(f)),
      zIndexInt: 4,
    ),
];
Set<Circle> mapCirclesFor(LocationSnapshot s) {
  final f = s.fix;
  final r = f?.accuracyMeters ?? -1;
  if (f == null || !r.isFinite || r <= 0 || r > 250) return const {};
  return {
    Circle(
      circleId: const .new('user-accuracy'),
      center: latLngFor(f.coordinate),
      radius: r,
      fillColor: BayHopColors.aiBlue.withValues(alpha: 0.08),
      strokeColor: BayHopColors.aiBlue.withValues(alpha: 0.25),
      strokeWidth: 1,
    ),
  };
}

List<MapPin> mapRoutePinsFor(MapRouteOverlay o) => [
  for (final (i, m) in o.markers.indexed)
    MapPin(
      id: 'route-${o.id}-$i',
      position: latLngFor(m.coordinate),
      title: m.label,
      spec: m.kind == .origin
          ? const .new(.origin)
          : m.kind == .destination
          ? const .new(.destination)
          : .new(.transfer, ringColor: m.color),
      zIndexInt: 5,
    ),
];
List<MapPin> mapPlacePinsFor(
  List<MapPlaceMarker> markers, {
  void Function(MapPlaceMarker marker)? onPlaceMarkerTap,
}) => [
  for (final m in markers)
    MapPin(
      id: 'place-${m.kind.name}-${m.id}',
      position: latLngFor(m.coordinate),
      title: m.sequence == null ? m.label : '${m.sequence}. ${m.label}',
      subtitle: m.subtitle,
      spec: m.kind == .savedItinerary
          ? .new(.itineraryStop, sequence: m.sequence ?? 0)
          : .new(m.kind == .searchResult ? .searchResult : .modelAnnotation),
      zIndexInt: m.kind == .searchResult
          ? 6
          : (m.kind == .savedItinerary ? 3 : 2),
      onTap: onPlaceMarkerTap == null ? null : () => onPlaceMarkerTap(m),
    ),
];
Set<Polyline> mapPolylinesFor(MapRouteOverlay? o) => {
  if (o != null)
    for (final (i, s) in o.segments.indexed)
      if (s.points.length >= 2)
        for (final (z, c, w, suf) in [
          (1, const Color(0xEFFFFFFF), s.dashed ? 8 : 9, '-halo'),
          (2, s.color, s.dashed ? 4 : 5, ''),
        ])
          Polyline(
            polylineId: .new('route-${o.id}-$i$suf'),
            points: [for (final p in s.points) latLngFor(p)],
            color: c,
            width: w,
            patterns: s.dashed
                ? [PatternItem.dash(20), PatternItem.gap(14)]
                : const [],
            zIndex: z,
          ),
};
List<LatLng> mapRoutePointsFor(MapRouteOverlay? o) =>
    o == null ? const [] : [for (final c in o.coordinates) latLngFor(c)];
LatLng latLngFor(LocationCoordinate c) => LatLng(c.latitude, c.longitude);
int? _heading(UserLocationFix f) => switch (f.headingDegrees) {
  final h? when !h.isNaN && h >= 0 && (f.speedMetersPerSecond ?? 0) > 0.5 =>
    ((h % 360) / 15).round() % 24,
  _ => null,
};
MapCameraDecision _d(LatLng c, double z, String s, [bool l = false, int? id]) =>
    (
      target: .new(center: c, zoom: z, signature: s, latLngOnly: l),
      consumedFocusId: id,
    );
MapCameraDecision _p(List<LatLng> pts, double z, String s) => (
  target: .fromPoints(points: pts, fallbackZoom: z, signature: s),
  consumedFocusId: null,
);
String _ll(LatLng c, int n) =>
    '${c.latitude.toStringAsFixed(n)},${c.longitude.toStringAsFixed(n)}';
(double, double, double, double) _extents(List<LatLng> p) => (
  p.map((e) => e.latitude).reduce(math.min),
  p.map((e) => e.latitude).reduce(math.max),
  p.map((e) => e.longitude).reduce(math.min),
  p.map((e) => e.longitude).reduce(math.max),
);
String _sig(List<LatLng> pts) {
  final (a, b, c, d) = _extents(pts);
  return '${pts.length},${a.toStringAsFixed(4)},${b.toStringAsFixed(4)},'
      '${c.toStringAsFixed(4)},${d.toStringAsFixed(4)}';
}
