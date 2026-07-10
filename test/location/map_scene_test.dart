import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/location/map_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

void main() {
  const bayArea = LatLng(37.789, -122.315);
  final capturedAt = DateTime(2026, 7, 6, 12);

  LocationSnapshot snapshotWithFix({double? heading, double? speed}) {
    return LocationSnapshot(
      status: LocationSnapshotStatus.available,
      capturedAt: capturedAt,
      fix: UserLocationFix(
        coordinate: const LocationCoordinate(latitude: 37.7, longitude: -122.4),
        accuracyMeters: 12,
        timestamp: capturedAt,
        headingDegrees: heading,
        speedMetersPerSecond: speed,
      ),
    );
  }

  LocationSnapshot idleSnapshot() =>
      LocationSnapshot.idle(capturedAt: capturedAt);

  MapRouteOverlay routeOverlay({bool dashed = false}) {
    return MapRouteOverlay(
      id: 'route-1',
      segments: [
        MapRouteSegment(
          points: const [
            LocationCoordinate(latitude: 37.70, longitude: -122.40),
            LocationCoordinate(latitude: 37.80, longitude: -122.30),
          ],
          color: const Color(0xFF2244AA),
          dashed: dashed,
        ),
      ],
      markers: const [
        MapRouteMarker(
          coordinate: LocationCoordinate(latitude: 37.70, longitude: -122.40),
          label: 'Origin',
          kind: MapRouteMarkerKind.origin,
          color: Color(0xFF2244AA),
        ),
      ],
    );
  }

  const searchMarker = MapPlaceMarker(
    id: 'p1',
    label: 'Ferry Building',
    coordinate: LocationCoordinate(latitude: 37.795, longitude: -122.393),
    kind: MapPlaceMarkerKind.searchResult,
  );

  group('mapCameraTargetFor priority order', () {
    test('a fresh focus request beats everything and is consumed once', () {
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [searchMarker],
        overlay: routeOverlay(),
        focus: const MapFocusRequest(
          id: 7,
          target: LocationCoordinate(latitude: 37.6, longitude: -122.5),
          zoom: 16,
        ),
        isFollowing: true,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, 'focus:7');
      expect(decision.target.zoom, 16);
      expect(decision.consumedFocusId, 7);

      final afterConsume = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [],
        focus: const MapFocusRequest(
          id: 7,
          target: LocationCoordinate(latitude: 37.6, longitude: -122.5),
        ),
        isFollowing: true,
        lastConsumedFocusId: 7,
        fallbackCenter: bayArea,
      );
      expect(afterConsume.target.signature, startsWith('follow:'));
      expect(afterConsume.consumedFocusId, isNull);
    });

    test('follow outranks route and place framing', () {
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [searchMarker],
        overlay: routeOverlay(),
        isFollowing: true,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, startsWith('follow:'));
      expect(decision.target.latLngOnly, isTrue);
    });

    test('route framing outranks search results and the fix', () {
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [searchMarker],
        overlay: routeOverlay(),
        isFollowing: false,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, startsWith('route:route-1:'));
      expect(decision.target.bounds, isNotNull);
    });

    test('search results outrank the fix', () {
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [searchMarker],
        isFollowing: false,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, startsWith('places:'));
    });

    test('the fix outranks the fallback center', () {
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [],
        isFollowing: false,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, startsWith('location:'));
      expect(decision.target.zoom, 14.2);
    });

    test('no fix falls back to the provided center', () {
      final decision = mapCameraTargetFor(
        snapshot: idleSnapshot(),
        placeMarkers: const [],
        isFollowing: false,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );

      expect(decision.target.signature, 'bay-area');
      expect(decision.target.center, bayArea);
      expect(decision.target.zoom, 10);
    });

    test('an empty overlay is ignored by callers that pass null', () {
      // The state maps empty overlays to null before calling; verify the
      // null path frames the fix.
      final decision = mapCameraTargetFor(
        snapshot: snapshotWithFix(),
        placeMarkers: const [],
        isFollowing: false,
        lastConsumedFocusId: 0,
        fallbackCenter: bayArea,
      );
      expect(decision.target.signature, startsWith('location:'));
    });
  });

  group('mapPolylinesFor', () {
    test('emits a halo + line pair per segment with shared points', () {
      final polylines = mapPolylinesFor(routeOverlay());

      expect(polylines, hasLength(2));
      final halo = polylines.singleWhere(
        (line) => line.polylineId.value.endsWith('-halo'),
      );
      final line = polylines.singleWhere(
        (line) => !line.polylineId.value.endsWith('-halo'),
      );
      expect(halo.points, line.points);
      expect(halo.zIndex, lessThan(line.zIndex));
      expect(halo.width, greaterThan(line.width));
      expect(line.color, const Color(0xFF2244AA));
      expect(line.patterns, isEmpty);
    });

    test('dashed segments dash both the halo and the line', () {
      final polylines = mapPolylinesFor(routeOverlay(dashed: true));

      for (final polyline in polylines) {
        expect(polyline.patterns, isNotEmpty);
      }
    });

    test('a null overlay renders nothing', () {
      expect(mapPolylinesFor(null), isEmpty);
    });
  });

  group('pins', () {
    test('the user dot hides its heading wedge while stationary', () {
      final stationary = mapLocationPinsFor(
        snapshotWithFix(heading: 90, speed: 0),
      );
      expect(stationary.single.spec.headingBucket, isNull);

      final moving = mapLocationPinsFor(snapshotWithFix(heading: 90, speed: 2));
      expect(moving.single.spec.headingBucket, 6);
    });

    test('no fix means no user pin and no accuracy ring', () {
      expect(mapLocationPinsFor(idleSnapshot()), isEmpty);
      expect(mapCirclesFor(idleSnapshot()), isEmpty);
    });

    test('coarse accuracy suppresses the ring', () {
      final coarse = LocationSnapshot(
        status: LocationSnapshotStatus.available,
        capturedAt: capturedAt,
        fix: UserLocationFix(
          coordinate: const LocationCoordinate(
            latitude: 37.7,
            longitude: -122.4,
          ),
          accuracyMeters: 900,
          timestamp: capturedAt,
        ),
      );
      expect(mapCirclesFor(coarse), isEmpty);
      expect(mapCirclesFor(snapshotWithFix()), hasLength(1));
    });

    test('place pins label saved itinerary stops with their sequence', () {
      const marker = MapPlaceMarker(
        id: 'stop-1',
        label: 'Ferry Building',
        coordinate: LocationCoordinate(latitude: 37.795, longitude: -122.393),
        kind: MapPlaceMarkerKind.savedItinerary,
        sequence: 2,
      );

      final pins = mapPlacePinsFor(const [marker]);
      expect(pins.single.title, '2. Ferry Building');
      expect(pins.single.onTap, isNull);

      MapPlaceMarker? tapped;
      final tappable = mapPlacePinsFor(
        const [marker],
        onPlaceMarkerTap: (marker) => tapped = marker,
      );
      tappable.single.onTap!();
      expect(tapped, same(marker));
    });

    test('model annotations use a distinct pin kind from search results', () {
      const modelMarker = MapPlaceMarker(
        id: 'same-place',
        label: 'Ferry Building',
        coordinate: LocationCoordinate(latitude: 37.795, longitude: -122.393),
        kind: MapPlaceMarkerKind.modelAnnotation,
      );

      final pins = mapPlacePinsFor(const [searchMarker, modelMarker]);
      final searchPin = pins.singleWhere(
        (pin) => pin.spec.kind == MapPinKind.searchResult,
      );
      final modelPin = pins.singleWhere(
        (pin) => pin.spec.kind == MapPinKind.modelAnnotation,
      );

      expect(modelPin.spec.kind, MapPinKind.modelAnnotation);
      expect(modelPin.spec, isNot(searchPin.spec));
    });
  });

  group('MapCameraTarget.fromPoints', () {
    test('a single point centers without bounds', () {
      final target = MapCameraTarget.fromPoints(
        points: const [LatLng(37.7, -122.4)],
        fallbackZoom: 12,
        signature: 'single',
      );
      expect(target.bounds, isNull);
      expect(target.center, const LatLng(37.7, -122.4));
    });

    test('multiple points produce bounds and a midpoint center', () {
      final target = MapCameraTarget.fromPoints(
        points: const [LatLng(37.70, -122.40), LatLng(37.80, -122.30)],
        fallbackZoom: 12,
        signature: 'multi',
      );
      expect(target.bounds, isNotNull);
      expect(target.center.latitude, closeTo(37.75, 1e-9));
      expect(target.center.longitude, closeTo(-122.35, 1e-9));
      expect(
        target.bounds!.southwest,
        const LatLng(37.70, -122.40),
      );
      expect(
        target.bounds!.northeast,
        const LatLng(37.80, -122.30),
      );
    });
  });
}
