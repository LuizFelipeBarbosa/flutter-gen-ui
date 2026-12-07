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
    this.shouldAnimate = true,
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
    if (a == b && c == d) {
      return .new(center: p.first, zoom: fallbackZoom, signature: signature);
    }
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
  final bool shouldAnimate;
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
  bool allowLocationCenter = true,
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
  if (!allowLocationCenter) {
    final c = coord == null ? fallbackCenter : latLngFor(coord);
    return (
      target: MapCameraTarget(
        center: c,
        zoom: coord == null ? 10 : 14.2,
        signature: 'idle',
        shouldAnimate: false,
      ),
      consumedFocusId: null,
    );
  }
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
      fillColor: BayHopColors.teal.withValues(alpha: 0.10),
      strokeColor: BayHopColors.teal.withValues(alpha: 0.28),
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
Set<Polyline> mapPolylinesFor(MapRouteOverlay? o, {bool? isWeb}) {
  if (o == null) return const {};
  final webDashed = isWeb ?? kIsWeb;
  final out = <Polyline>{};
  for (final (i, s) in o.segments.indexed) {
    if (s.points.length < 2) continue;
    final pts = [for (final p in s.points) latLngFor(p)];
    if (s.dashed && webDashed) {
      final dashes = _webDashSegments(pts);
      for (final (dIdx, seg) in dashes.indexed) {
        out.addAll([
          Polyline(
            polylineId: .new('route-${o.id}-$i-d$dIdx-halo'),
            points: seg,
            color: const Color(0xEFFFFFFF),
            width: 8,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 1,
          ),
          Polyline(
            polylineId: .new('route-${o.id}-$i-d$dIdx'),
            points: seg,
            color: s.color,
            width: 4,
            jointType: JointType.round,
            startCap: Cap.roundCap,
            endCap: Cap.roundCap,
            zIndex: 2,
          ),
        ]);
      }
      continue;
    }
    for (final (z, c, w, suf) in [
      (1, const Color(0xEFFFFFFF), s.dashed ? 8 : 9, '-halo'),
      (2, s.color, s.dashed ? 4 : 5, ''),
    ]) {
      out.add(
        Polyline(
          polylineId: .new('route-${o.id}-$i$suf'),
          points: pts,
          color: c,
          width: w,
          jointType: JointType.round,
          startCap: Cap.roundCap,
          endCap: Cap.roundCap,
          patterns: s.dashed
              ? [PatternItem.dash(20), PatternItem.gap(14)]
              : const [],
          zIndex: z,
        ),
      );
    }
  }
  return out;
}

List<List<LatLng>> _webDashSegments(List<LatLng> pts) {
  final cum = <double>[0];
  for (var i = 1; i < pts.length; i++) {
    final d = distanceMetersBetween(
      LocationCoordinate(
        latitude: pts[i - 1].latitude,
        longitude: pts[i - 1].longitude,
      ),
      LocationCoordinate(
        latitude: pts[i].latitude,
        longitude: pts[i].longitude,
      ),
    );
    cum.add(cum.last + (d.isFinite ? d : 0));
  }
  final total = cum.last;
  if (total < 15) return [pts];
  final step = math.max(total / 36, 18);
  final dashLen = step * 0.55;

  LatLng atDist(double dist) {
    final d = dist.clamp(0.0, total);
    for (var i = 1; i < cum.length; i++) {
      if (d <= cum[i] || i == cum.length - 1) {
        final span = cum[i] - cum[i - 1];
        final t = span <= 0 ? 0.0 : ((d - cum[i - 1]) / span).clamp(0.0, 1.0);
        return LatLng(
          pts[i - 1].latitude + (pts[i].latitude - pts[i - 1].latitude) * t,
          pts[i - 1].longitude + (pts[i].longitude - pts[i - 1].longitude) * t,
        );
      }
    }
    return pts.last;
  }

  final dashes = <List<LatLng>>[];
  for (var pos = 0.0; pos < total && dashes.length < 40; pos += step) {
    final end = math.min(pos + dashLen, total);
    if (end - pos >= 2) dashes.add([atDist(pos), atDist(end)]);
  }
  return dashes.isEmpty ? [pts] : dashes;
}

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
