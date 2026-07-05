import 'dart:async';
import 'dart:math' as math;

import 'package:bayhop/location/google_maps_javascript_loader.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class GoogleMapBackground extends StatefulWidget {
  const GoogleMapBackground({
    required this.location,
    this.onRequestLocation,
    this.routeOverlayListenable,
    this.placeOverlayListenable,
    this.focusListenable,
    this.followListenable,
    this.onFollowInterrupted,
    this.onPlaceMarkerTap,
    super.key,
  });

  final ValueListenable<LocationSnapshot> location;
  final Future<void> Function()? onRequestLocation;
  final ValueListenable<MapRouteOverlay?>? routeOverlayListenable;
  final ValueListenable<List<MapPlaceMarker>>? placeOverlayListenable;

  /// One-shot camera requests (itinerary stop taps, the recenter button).
  final ValueListenable<MapFocusRequest?>? focusListenable;

  /// While true (and a fix exists), the camera tracks the user's live fix,
  /// overriding route/place auto-framing.
  final ValueListenable<bool>? followListenable;

  /// Fired when a user gesture moves the camera, so the owner can turn
  /// follow mode off.
  final VoidCallback? onFollowInterrupted;

  /// Fired when a place pin (search result or saved itinerary stop) is
  /// tapped; enables the directions flow.
  final void Function(MapPlaceMarker marker)? onPlaceMarkerTap;

  @override
  State<GoogleMapBackground> createState() => _GoogleMapBackgroundState();
}

class _GoogleMapBackgroundState extends State<GoogleMapBackground> {
  static const _bayAreaCenter = LatLng(37.789, -122.315);
  static const _mapsApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');

  /// Camera padding keeps the focus above the bottom sheet; it tightens on
  /// narrow phones so the map is not over-cropped. See [BayHopResponsive].
  EdgeInsets get _mapPadding => BayHopResponsive.mapCameraPaddingFor(context);
  static const _appPinsOnlyMapStyle = '''
[
  {
    "featureType": "poi",
    "elementType": "labels",
    "stylers": [
      {
        "visibility": "off"
      }
    ]
  },
  {
    "featureType": "transit.station",
    "elementType": "labels",
    "stylers": [
      {
        "visibility": "off"
      }
    ]
  }
]
''';

  final MapPinIconCache _iconCache = MapPinIconCache();
  GoogleMapController? _controller;
  Future<String?>? _mapsJavaScriptLoadFuture;
  String? _mapsJavaScriptLoadError;
  _CameraTarget? _pendingCameraTarget;
  String? _lastScheduledCameraSignature;
  String? _lastAppliedCameraSignature;
  int _lastConsumedFocusId = 0;

  /// The plugin fires onCameraMoveStarted for programmatic animations too;
  /// this flag (cleared on idle) is how a user gesture is told apart.
  bool _isProgrammaticCameraMove = false;

  @override
  void initState() {
    super.initState();
    _iconCache.addListener(_onIconsReady);
  }

  @override
  void dispose() {
    _iconCache
      ..removeListener(_onIconsReady)
      ..dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _onIconsReady() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LocationSnapshot>(
      valueListenable: widget.location,
      builder: (context, snapshot, _) {
        return _buildWithFollow(snapshot: snapshot);
      },
    );
  }

  Widget _buildWithFollow({required LocationSnapshot snapshot}) {
    final followListenable = widget.followListenable;
    if (followListenable == null) {
      return _buildWithFocus(snapshot: snapshot, isFollowing: false);
    }

    return ValueListenableBuilder<bool>(
      valueListenable: followListenable,
      builder: (context, isFollowing, _) {
        return _buildWithFocus(snapshot: snapshot, isFollowing: isFollowing);
      },
    );
  }

  Widget _buildWithFocus({
    required LocationSnapshot snapshot,
    required bool isFollowing,
  }) {
    final focusListenable = widget.focusListenable;
    if (focusListenable == null) {
      return _buildWithRoute(snapshot: snapshot, isFollowing: isFollowing);
    }

    return ValueListenableBuilder<MapFocusRequest?>(
      valueListenable: focusListenable,
      builder: (context, focus, _) {
        return _buildWithRoute(
          snapshot: snapshot,
          isFollowing: isFollowing,
          focus: focus,
        );
      },
    );
  }

  Widget _buildWithRoute({
    required LocationSnapshot snapshot,
    required bool isFollowing,
    MapFocusRequest? focus,
  }) {
    final routeListenable = widget.routeOverlayListenable;
    if (routeListenable == null) {
      return _buildWithPlaces(
        snapshot: snapshot,
        isFollowing: isFollowing,
        focus: focus,
      );
    }

    return ValueListenableBuilder<MapRouteOverlay?>(
      valueListenable: routeListenable,
      builder: (context, overlay, _) {
        return _buildWithPlaces(
          snapshot: snapshot,
          isFollowing: isFollowing,
          focus: focus,
          overlay: overlay,
        );
      },
    );
  }

  Widget _buildWithPlaces({
    required LocationSnapshot snapshot,
    required bool isFollowing,
    MapFocusRequest? focus,
    MapRouteOverlay? overlay,
  }) {
    final placeListenable = widget.placeOverlayListenable;
    if (placeListenable == null) {
      return _buildMapStack(
        snapshot: snapshot,
        isFollowing: isFollowing,
        focus: focus,
        overlay: overlay,
        placeMarkers: const [],
      );
    }

    return ValueListenableBuilder<List<MapPlaceMarker>>(
      valueListenable: placeListenable,
      builder: (context, placeMarkers, _) {
        return _buildMapStack(
          snapshot: snapshot,
          isFollowing: isFollowing,
          focus: focus,
          overlay: overlay,
          placeMarkers: placeMarkers,
        );
      },
    );
  }

  Widget _buildMapStack({
    required LocationSnapshot snapshot,
    required List<MapPlaceMarker> placeMarkers,
    required bool isFollowing,
    MapFocusRequest? focus,
    MapRouteOverlay? overlay,
  }) {
    final activeOverlay = overlay == null || overlay.isEmpty ? null : overlay;
    final fallback = _blockingFallbackFor(snapshot);
    final cameraTarget = _cameraTargetFor(
      snapshot,
      activeOverlay,
      placeMarkers,
      focus,
      isFollowing: isFollowing,
    );
    final mapPins = _mapPinsFor(
      snapshot: snapshot,
      overlay: activeOverlay,
      placeMarkers: placeMarkers,
    );

    if (fallback == null) {
      _scheduleCameraUpdate(cameraTarget);
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        if (fallback == null)
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: cameraTarget.center,
              zoom: cameraTarget.zoom,
            ),
            onMapCreated: _handleMapCreated,
            onCameraMoveStarted: _handleCameraMoveStarted,
            onCameraIdle: _handleCameraIdle,
            markers: _markersFor(mapPins),
            polylines: _polylinesFor(activeOverlay),
            circles: _circlesFor(snapshot),
            padding: _mapPadding,
            style: _appPinsOnlyMapStyle,
            minMaxZoomPreference: const MinMaxZoomPreference(9, 18),
            mapToolbarEnabled: false,
            myLocationButtonEnabled: false,
            webGestureHandling: WebGestureHandling.greedy,
            gestureRecognizers: const {
              Factory<OneSequenceGestureRecognizer>(
                EagerGestureRecognizer.new,
              ),
            },
            zoomControlsEnabled: false,
            compassEnabled: false,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
          )
        else
          const _MapBackdrop(),
        const IgnorePointer(child: _MapScrim()),
        if (fallback ?? _locationFallbackFor(snapshot) case final banner?)
          Positioned(
            top: MediaQuery.paddingOf(context).top + 78,
            left: 16,
            right: 16,
            child: banner,
          ),
      ],
    );
  }

  void _handleMapCreated(GoogleMapController controller) {
    _controller = controller;

    final target = _pendingCameraTarget;
    if (target != null) {
      unawaited(_applyCameraTarget(target));
    }
  }

  void _handleCameraMoveStarted() {
    if (_isProgrammaticCameraMove) return;
    widget.onFollowInterrupted?.call();
  }

  void _handleCameraIdle() {
    _isProgrammaticCameraMove = false;
  }

  void _scheduleCameraUpdate(_CameraTarget target) {
    _pendingCameraTarget = target;
    if (_lastScheduledCameraSignature == target.signature) return;
    _lastScheduledCameraSignature = target.signature;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _pendingCameraTarget?.signature != target.signature) {
        return;
      }
      unawaited(_applyCameraTarget(target));
    });
  }

  Future<void> _applyCameraTarget(_CameraTarget target) async {
    final controller = _controller;
    if (controller == null || _lastAppliedCameraSignature == target.signature) {
      return;
    }

    _lastAppliedCameraSignature = target.signature;
    final update = target.latLngOnly
        ? CameraUpdate.newLatLng(target.center)
        : target.bounds == null
        ? CameraUpdate.newLatLngZoom(target.center, target.zoom)
        : CameraUpdate.newLatLngBounds(target.bounds!, 52);
    _isProgrammaticCameraMove = true;
    await controller.animateCamera(update);
  }

  _CameraTarget _cameraTargetFor(
    LocationSnapshot snapshot,
    MapRouteOverlay? overlay,
    List<MapPlaceMarker> placeMarkers,
    MapFocusRequest? focus, {
    required bool isFollowing,
  }) {
    // A fresh focus request (its id is a nonce) beats every passive target
    // once; afterwards the passive priority order resumes.
    if (focus != null && focus.id != _lastConsumedFocusId) {
      _lastConsumedFocusId = focus.id;
      return _CameraTarget(
        center: _latLngFor(focus.target),
        zoom: focus.zoom,
        signature: 'focus:${focus.id}',
      );
    }

    // Follow mode tracks every fix, keeping whatever zoom the user set
    // (latLngOnly), and outranks route/place framing so they don't fight
    // the moving camera.
    final followCoordinate = isFollowing ? snapshot.fix?.coordinate : null;
    if (followCoordinate != null) {
      final center = _latLngFor(followCoordinate);
      return _CameraTarget(
        center: center,
        zoom: 15,
        latLngOnly: true,
        signature:
            'follow:${center.latitude.toStringAsFixed(5)},'
            '${center.longitude.toStringAsFixed(5)}',
      );
    }

    final routePoints = _routePointsFor(overlay);
    if (routePoints.isNotEmpty) {
      return _CameraTarget.fromPoints(
        points: routePoints,
        fallbackZoom: 10.8,
        signature: 'route:${overlay?.id}:${_pointsSignature(routePoints)}',
      );
    }

    final searchResultPoints = [
      for (final marker in placeMarkers)
        if (marker.kind == MapPlaceMarkerKind.searchResult)
          _latLngFor(marker.coordinate),
    ];
    if (searchResultPoints.isNotEmpty) {
      return _CameraTarget.fromPoints(
        points: searchResultPoints,
        fallbackZoom: 14,
        signature: 'places:${_pointsSignature(searchResultPoints)}',
      );
    }

    final coordinate = snapshot.fix?.coordinate;
    if (coordinate == null) {
      return const _CameraTarget(
        center: _bayAreaCenter,
        zoom: 10,
        signature: 'bay-area',
      );
    }

    final center = _latLngFor(coordinate);
    return _CameraTarget(
      center: center,
      zoom: 14.2,
      signature:
          'location:${center.latitude.toStringAsFixed(4)},'
          '${center.longitude.toStringAsFixed(4)}',
    );
  }

  List<_MapPin> _mapPinsFor({
    required LocationSnapshot snapshot,
    required List<MapPlaceMarker> placeMarkers,
    MapRouteOverlay? overlay,
  }) {
    return [
      ..._locationPinsFor(snapshot),
      if (overlay != null) ..._routePinsFor(overlay),
      ..._placePinsFor(placeMarkers),
    ];
  }

  List<_MapPin> _locationPinsFor(LocationSnapshot snapshot) {
    final fix = snapshot.fix;
    if (fix == null) return const [];

    return [
      _MapPin(
        id: 'user-location',
        position: _latLngFor(fix.coordinate),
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
  Set<Circle> _circlesFor(LocationSnapshot snapshot) {
    final fix = snapshot.fix;
    if (fix == null) return const {};

    final radius = fix.accuracyMeters;
    if (!radius.isFinite || radius <= 0 || radius > 250) return const {};

    return {
      Circle(
        circleId: const CircleId('user-accuracy'),
        center: _latLngFor(fix.coordinate),
        radius: radius,
        fillColor: BayHopColors.aiBlue.withValues(alpha: 0.08),
        strokeColor: BayHopColors.aiBlue.withValues(alpha: 0.25),
        strokeWidth: 1,
      ),
    };
  }

  List<_MapPin> _routePinsFor(MapRouteOverlay overlay) {
    return [
      for (var index = 0; index < overlay.markers.length; index++)
        _MapPin(
          id: 'route-${overlay.id}-$index',
          position: _latLngFor(overlay.markers[index].coordinate),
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

  List<_MapPin> _placePinsFor(List<MapPlaceMarker> markers) {
    final onPlaceMarkerTap = widget.onPlaceMarkerTap;
    return [
      for (final marker in markers)
        _MapPin(
          id: 'place-${marker.kind.name}-${marker.id}',
          position: _latLngFor(marker.coordinate),
          title: marker.sequence == null
              ? marker.label
              : '${marker.sequence}. ${marker.label}',
          subtitle: marker.subtitle,
          spec: marker.kind == MapPlaceMarkerKind.savedItinerary
              ? MapPinSpec(
                  MapPinKind.itineraryStop,
                  sequence: marker.sequence ?? 0,
                )
              : const MapPinSpec(MapPinKind.searchResult),
          zIndexInt: marker.kind == MapPlaceMarkerKind.savedItinerary ? 3 : 6,
          onTap: onPlaceMarkerTap == null
              ? null
              : () => onPlaceMarkerTap(marker),
        ),
    ];
  }

  Set<Marker> _markersFor(List<_MapPin> pins) {
    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);

    return {
      for (final pin in pins)
        // Omit markers whose icon has not rasterized yet; the cache notifies
        // and the map rebuilds within a frame or two.
        if (_iconCache.iconFor(pin.spec, devicePixelRatio) case final icon?)
          Marker(
            markerId: MarkerId(pin.id),
            position: pin.position,
            infoWindow: InfoWindow(title: pin.title, snippet: pin.subtitle),
            icon: icon,
            anchor: pin.spec.anchor,
            zIndexInt: pin.zIndexInt,
            onTap: pin.onTap,
            consumeTapEvents: pin.onTap != null,
          ),
    };
  }

  Set<Polyline> _polylinesFor(MapRouteOverlay? overlay) {
    if (overlay == null) return const {};

    final polylines = <Polyline>{};
    for (var index = 0; index < overlay.segments.length; index++) {
      final segment = overlay.segments[index];
      if (segment.points.length < 2) continue;

      final points = [
        for (final point in segment.points) _latLngFor(point),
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

  List<LatLng> _routePointsFor(MapRouteOverlay? overlay) {
    if (overlay == null) return const [];
    return [
      for (final coordinate in overlay.coordinates) _latLngFor(coordinate),
    ];
  }

  Widget? _blockingFallbackFor(LocationSnapshot snapshot) {
    if (!_isSupportedPlatform) {
      return const _MapFallbackBanner(
        title: 'Google Maps unsupported',
        message:
            'Interactive Google Maps are available on Android, iOS, and web.',
      );
    }

    if (_mapsApiKey.trim().isEmpty) {
      return const _MapFallbackBanner(
        title: 'Google Maps API key missing',
        message:
            'Add GOOGLE_MAPS_API_KEY to your local run config to enable '
            'the map.',
      );
    }

    if (googleMapsJavaScriptSdkRequired) {
      if (_mapsJavaScriptLoadError case final error?) {
        return _MapFallbackBanner(
          title: 'Google Maps unavailable',
          message: error,
        );
      }

      if (!isGoogleMapsJavaScriptSdkReady) {
        _startMapsJavaScriptLoad();
        return const _MapFallbackBanner(
          title: 'Loading Google Maps',
          message: 'Preparing the interactive map.',
          isBusy: true,
        );
      }
    }

    if (_isWidgetTest) {
      return const _MapFallbackBanner(
        title: 'Google Maps disabled in tests',
        message: 'Map markers are still available through the overlay state.',
      );
    }

    return null;
  }

  void _startMapsJavaScriptLoad() {
    if (_mapsJavaScriptLoadFuture != null || _isWidgetTest) return;

    _mapsJavaScriptLoadFuture = ensureGoogleMapsJavaScriptSdkLoaded(
      apiKey: _mapsApiKey,
    );
    unawaited(
      _mapsJavaScriptLoadFuture!.then((error) {
        if (!mounted) return;
        setState(() {
          _mapsJavaScriptLoadError = error;
        });
      }),
    );
  }

  Widget? _locationFallbackFor(LocationSnapshot snapshot) {
    switch (snapshot.status) {
      case LocationSnapshotStatus.idle:
        return _MapFallbackBanner(
          title: 'Location not shared',
          message: 'Use current location to find nearby Bay Area transit.',
          onPressed: widget.onRequestLocation,
        );
      case LocationSnapshotStatus.locating:
        return const _MapFallbackBanner(
          title: 'Locating',
          message: 'Finding the nearest transit stop.',
          isBusy: true,
        );
      case LocationSnapshotStatus.available:
        return null;
      case LocationSnapshotStatus.serviceDisabled:
        return const _MapFallbackBanner(
          title: 'Location services are off',
          message: 'Turn on location services or search by station name.',
        );
      case LocationSnapshotStatus.permissionDenied:
      case LocationSnapshotStatus.permissionDeniedForever:
        return const _MapFallbackBanner(
          title: 'Location permission denied',
          message: 'Search by station name or update location permissions.',
        );
      case LocationSnapshotStatus.unavailable:
        return _MapFallbackBanner(
          title: 'Location unavailable',
          message: snapshot.message ?? 'Search by station name instead.',
          onPressed: widget.onRequestLocation,
        );
    }
  }

  bool get _isSupportedPlatform {
    if (kIsWeb) return true;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android || TargetPlatform.iOS => true,
      TargetPlatform.fuchsia ||
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => false,
    };
  }

  bool get _isWidgetTest {
    var isWidgetTest = false;
    assert(
      () {
        isWidgetTest = WidgetsBinding.instance.runtimeType.toString().contains(
          'TestWidgetsFlutterBinding',
        );
        return true;
      }(),
      'Widget tests should use the static map fallback.',
    );
    return isWidgetTest;
  }
}

class _CameraTarget {
  const _CameraTarget({
    required this.center,
    required this.zoom,
    required this.signature,
    this.bounds,
    this.latLngOnly = false,
  });

  factory _CameraTarget.fromPoints({
    required List<LatLng> points,
    required double fallbackZoom,
    required String signature,
  }) {
    if (points.length == 1) {
      return _CameraTarget(
        center: points.single,
        zoom: fallbackZoom,
        signature: signature,
      );
    }

    return _CameraTarget(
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

class _MapPin {
  const _MapPin({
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

class _MapBackdrop extends StatelessWidget {
  const _MapBackdrop();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        color: Color(0xFFE7EDF0),
      ),
      child: SizedBox.expand(),
    );
  }
}

class _MapScrim extends StatelessWidget {
  const _MapScrim();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x33FFFFFF),
            Color(0x0DFFFFFF),
            Color(0x55FFFFFF),
          ],
          stops: [0, 0.48, 1],
        ),
      ),
    );
  }
}

class _MapFallbackBanner extends StatelessWidget {
  const _MapFallbackBanner({
    required this.title,
    required this.message,
    this.onPressed,
    this.isBusy = false,
  });

  final String title;
  final String message;
  final Future<void> Function()? onPressed;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final action = onPressed;

    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xEAFFFFFF),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x26121C26),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            children: [
              if (isBusy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                const Icon(Icons.map_rounded, size: 20),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF151A20),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.25,
                        color: Color(0xFF5E6872),
                      ),
                    ),
                  ],
                ),
              ),
              if (action != null) ...[
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => action().ignore(),
                  child: const Text('Use'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

LatLng _latLngFor(LocationCoordinate coordinate) {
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
