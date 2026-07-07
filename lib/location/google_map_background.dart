import 'dart:async';

import 'package:bayhop/location/google_maps_javascript_loader.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/location/map_scene.dart';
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
    this.onCameraActivity,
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

  /// Fired when the camera starts and stops moving — including programmatic
  /// animations, which repaint the backdrop just like gestures do — so the
  /// shell can drop expensive chrome effects while the map is in motion.
  final void Function({required bool moving})? onCameraActivity;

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
  MapCameraTarget? _pendingCameraTarget;
  String? _lastScheduledCameraSignature;
  String? _lastAppliedCameraSignature;
  int _lastConsumedFocusId = 0;

  /// The plugin fires onCameraMoveStarted for programmatic animations too;
  /// this flag (cleared on idle) is how a user gesture is told apart.
  bool _isProgrammaticCameraMove = false;

  // Scene slices, each recomputed only when its source listenable changes.
  // A GPS fix no longer re-derives route polylines (O(points) LatLng
  // allocations) or place pins; unchanged slices pass identical Set/List
  // instances to GoogleMap so the plugin's diffs are trivially empty.
  List<MapPin> _locationPins = const [];
  Set<Circle> _circles = const {};
  Set<Polyline> _routePolylines = const {};
  List<MapPin> _routePins = const [];
  List<MapPin> _placePins = const [];
  MapCameraTarget _cameraTarget = const MapCameraTarget(
    center: _bayAreaCenter,
    zoom: 10,
    signature: 'bay-area',
  );

  @override
  void initState() {
    super.initState();
    _iconCache.addListener(_onIconsReady);
    _subscribeSources(widget);
    _recomputeAllSlices();
  }

  @override
  void didUpdateWidget(covariant GoogleMapBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _unsubscribeSources(oldWidget);
    _subscribeSources(widget);
    _recomputeAllSlices();
  }

  @override
  void dispose() {
    _unsubscribeSources(widget);
    _iconCache
      ..removeListener(_onIconsReady)
      ..dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _subscribeSources(GoogleMapBackground target) {
    target.location.addListener(_onLocationChanged);
    target.followListenable?.addListener(_onCameraInputChanged);
    target.focusListenable?.addListener(_onCameraInputChanged);
    target.routeOverlayListenable?.addListener(_onRouteChanged);
    target.placeOverlayListenable?.addListener(_onPlacesChanged);
  }

  void _unsubscribeSources(GoogleMapBackground target) {
    target.location.removeListener(_onLocationChanged);
    target.followListenable?.removeListener(_onCameraInputChanged);
    target.focusListenable?.removeListener(_onCameraInputChanged);
    target.routeOverlayListenable?.removeListener(_onRouteChanged);
    target.placeOverlayListenable?.removeListener(_onPlacesChanged);
  }

  void _onIconsReady() {
    if (mounted) setState(() {});
  }

  MapRouteOverlay? get _activeOverlay {
    final overlay = widget.routeOverlayListenable?.value;
    return overlay == null || overlay.isEmpty ? null : overlay;
  }

  void _recomputeAllSlices() {
    _recomputeLocationSlice();
    _recomputeRouteSlice();
    _recomputePlacesSlice();
    _recomputeCamera();
  }

  void _recomputeLocationSlice() {
    final snapshot = widget.location.value;
    _locationPins = mapLocationPinsFor(snapshot);
    _circles = mapCirclesFor(snapshot);
  }

  void _recomputeRouteSlice() {
    final overlay = _activeOverlay;
    _routePolylines = mapPolylinesFor(overlay);
    _routePins = overlay == null ? const [] : mapRoutePinsFor(overlay);
  }

  void _recomputePlacesSlice() {
    _placePins = mapPlacePinsFor(
      widget.placeOverlayListenable?.value ?? const [],
      onPlaceMarkerTap: widget.onPlaceMarkerTap,
    );
  }

  void _recomputeCamera() {
    final decision = mapCameraTargetFor(
      snapshot: widget.location.value,
      placeMarkers: widget.placeOverlayListenable?.value ?? const [],
      overlay: _activeOverlay,
      focus: widget.focusListenable?.value,
      isFollowing: widget.followListenable?.value ?? false,
      lastConsumedFocusId: _lastConsumedFocusId,
      fallbackCenter: _bayAreaCenter,
    );
    if (decision.consumedFocusId case final id?) {
      _lastConsumedFocusId = id;
    }
    _cameraTarget = decision.target;
    // Scheduling before the map exists is safe: the pending target is
    // applied in _handleMapCreated.
    _scheduleCameraUpdate(decision.target);
  }

  void _onLocationChanged() {
    _recomputeLocationSlice();
    _recomputeCamera();
    // setState also schedules the frame whose end runs the camera's
    // post-frame callback.
    if (mounted) setState(() {});
  }

  void _onRouteChanged() {
    _recomputeRouteSlice();
    _recomputeCamera();
    if (mounted) setState(() {});
  }

  void _onPlacesChanged() {
    _recomputePlacesSlice();
    _recomputeCamera();
    if (mounted) setState(() {});
  }

  void _onCameraInputChanged() {
    _recomputeCamera();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.location.value;
    final fallback = _blockingFallbackFor(snapshot);
    final cameraTarget = _cameraTarget;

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
            markers: _markersFor([
              ..._locationPins,
              ..._routePins,
              ..._placePins,
            ]),
            polylines: _routePolylines,
            circles: _circles,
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
    widget.onCameraActivity?.call(moving: true);
    if (_isProgrammaticCameraMove) return;
    widget.onFollowInterrupted?.call();
  }

  void _handleCameraIdle() {
    _isProgrammaticCameraMove = false;
    widget.onCameraActivity?.call(moving: false);
  }

  void _scheduleCameraUpdate(MapCameraTarget target) {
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

  Future<void> _applyCameraTarget(MapCameraTarget target) async {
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

  Set<Marker> _markersFor(List<MapPin> pins) {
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
