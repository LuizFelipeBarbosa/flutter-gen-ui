import 'dart:async';

import 'package:bayhop/location/google_maps_javascript_loader.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_pin_icons.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/location/map_route_overlay.dart';
import 'package:bayhop/location/map_scene.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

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
  final ValueListenable<MapFocusRequest?>? focusListenable;
  final ValueListenable<bool>? followListenable;
  final VoidCallback? onFollowInterrupted;
  final void Function(MapPlaceMarker marker)? onPlaceMarkerTap;
  final void Function({required bool moving})? onCameraActivity;
  @override
  State<GoogleMapBackground> createState() => _GoogleMapBackgroundState();
}

class _GoogleMapBackgroundState extends State<GoogleMapBackground> {
  static const _bay = LatLng(37.789, -122.315);
  static const _key = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
  static const _style =
      '['
      '{"elementType":"geometry","stylers":[{"color":"#F3EFE6"}]},'
      '{"elementType":"labels.icon","stylers":[{"visibility":"off"}]},'
      '{"elementType":"labels.text.fill","stylers":[{"color":"#635E56"}]},'
      '{"elementType":"labels.text.stroke",'
      '"stylers":[{"color":"#F6F4EF"},{"weight":2}]},'
      '{"featureType":"administrative.land_parcel",'
      '"stylers":[{"visibility":"off"}]},'
      '{"featureType":"landscape.natural","elementType":"geometry",'
      '"stylers":[{"color":"#EFECE4"}]},'
      '{"featureType":"poi","stylers":[{"visibility":"off"}]},'
      '{"featureType":"poi.park","elementType":"geometry",'
      '"stylers":[{"visibility":"on"},{"color":"#E2E9D8"}]},'
      '{"featureType":"road","elementType":"geometry",'
      '"stylers":[{"color":"#FFFFFF"}]},'
      '{"featureType":"road","elementType":"geometry.stroke",'
      '"stylers":[{"color":"#E3DDD2"},{"weight":1}]},'
      '{"featureType":"road.highway","elementType":"geometry",'
      '"stylers":[{"color":"#EBE4D5"}]},'
      '{"featureType":"road.highway","elementType":"geometry.stroke",'
      '"stylers":[{"color":"#D7CEBE"}]},'
      '{"featureType":"transit.line","elementType":"geometry",'
      '"stylers":[{"visibility":"on"},{"color":"#D3CDC1"}]},'
      '{"featureType":"transit.station","elementType":"labels",'
      '"stylers":[{"visibility":"off"}]},'
      '{"featureType":"water","elementType":"geometry",'
      '"stylers":[{"color":"#D5E2E6"}]},'
      '{"featureType":"water","elementType":"labels.text.fill",'
      '"stylers":[{"color":"#6F868D"}]}'
      ']';
  static const _gestures = {
    Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
  };
  final _iconCache = MapPinIconCache();
  GoogleMapController? _controller;
  Future<String?>? _jsFuture;
  String? _jsError;
  String? _scheduledSig;
  String? _appliedSig;
  int _lastFocusId = 0;
  int? _pendingFocusId;
  int _programmaticMoves = 0;
  bool _userTookControl = false;
  bool _hasAutoCenteredLocation = false;
  bool _wasFollowing = false;
  List<MapPin> _locPins = const [];
  Set<Circle> _circles = const {};
  Set<Polyline> _polylines = const {};
  List<MapPin> _routePins = const [];
  List<MapPin> _placePins = const [];
  late MapCameraTarget _cam;
  @override
  void initState() {
    super.initState();
    _iconCache.addListener(_rebuild);
    _bind(widget, true);
    _recompute(true, true, true, false);
    if (googleMapsJavaScriptSdkRequired &&
        _key.trim().isNotEmpty &&
        !isGoogleMapsJavaScriptSdkReady) {
      _startMapsJs();
    }
  }

  @override
  void didUpdateWidget(covariant GoogleMapBackground old) {
    super.didUpdateWidget(old);
    final w = widget;
    final loc = old.location != w.location;
    final route = old.routeOverlayListenable != w.routeOverlayListenable;
    final places =
        old.placeOverlayListenable != w.placeOverlayListenable ||
        old.onPlaceMarkerTap != w.onPlaceMarkerTap;
    final cam =
        old.followListenable != w.followListenable ||
        old.focusListenable != w.focusListenable;
    if (!loc && !route && !places && !cam) return;
    _bind(old, false);
    _bind(w, true);
    _recompute(loc, route, places, false);
  }

  @override
  void dispose() {
    _bind(widget, false);
    _iconCache
      ..removeListener(_rebuild)
      ..dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _bind(GoogleMapBackground t, bool add) {
    void f(Listenable? l, VoidCallback cb) =>
        add ? l?.addListener(cb) : l?.removeListener(cb);
    f(t.location, _onLoc);
    f(t.followListenable, _onCam);
    f(t.focusListenable, _onCam);
    f(t.routeOverlayListenable, _onRoute);
    f(t.placeOverlayListenable, _onPlaces);
  }

  void _rebuild() {
    if (mounted) setState(() {});
  }

  void _onLoc() => _recompute(true, false, false);
  void _onRoute() => _recompute(false, true, false);
  void _onPlaces() => _recompute(false, false, true);
  void _onCam() => _recompute(false, false, false);
  void _recompute(bool loc, bool route, bool places, [bool ui = true]) {
    final snap = widget.location.value;
    final raw = widget.routeOverlayListenable?.value;
    final ov = raw == null || raw.isEmpty ? null : raw;
    final pm = widget.placeOverlayListenable?.value ?? const [];
    if (loc) {
      _locPins = mapLocationPinsFor(snap);
      _circles = mapCirclesFor(snap);
    }
    if (route) {
      _polylines = mapPolylinesFor(ov);
      _routePins = ov == null ? const [] : mapRoutePinsFor(ov);
    }
    if (places) {
      _placePins = mapPlacePinsFor(
        pm,
        onPlaceMarkerTap: widget.onPlaceMarkerTap,
      );
    }
    final isFollowing = widget.followListenable?.value ?? false;
    if (_wasFollowing && !isFollowing) _hasAutoCenteredLocation = true;
    _wasFollowing = isFollowing;
    final d = mapCameraTargetFor(
      snapshot: snap,
      placeMarkers: pm,
      overlay: ov,
      focus: widget.focusListenable?.value,
      isFollowing: isFollowing,
      lastConsumedFocusId: _lastFocusId,
      fallbackCenter: _bay,
      allowLocationCenter: !_userTookControl && !_hasAutoCenteredLocation,
    );
    final t = _cam = d.target;
    final focusId = d.consumedFocusId;
    if (focusId != null) _pendingFocusId = focusId;
    if (t.shouldAnimate && _scheduledSig != t.signature) {
      _scheduledSig = t.signature;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _cam.signature == t.signature) {
          unawaited(_applyCamera(t, focusId: focusId));
        }
      });
    }
    if (ui) _rebuild();
  }

  @override
  Widget build(BuildContext context) {
    final blocking = _blockingBanner();
    final banner = blocking ?? _locationBanner(widget.location.value);
    final wide = BayHopResponsive.isWide(context);
    final top = MediaQuery.paddingOf(context).top;
    return Stack(
      fit: .expand,
      children: [
        if (blocking == null)
          _map(context)
        else
          const ColoredBox(color: BayHopColors.bgBottom),
        if (banner != null)
          Positioned(
            top: wide ? top + 12 : top + 76,
            left: wide ? BayHopResponsive.desktopSidebarWidth + 32 : 16,
            right: wide ? 82 : 80,
            child: _buildBanner(banner),
          ),
      ],
    );
  }

  Widget _map(BuildContext context) => GoogleMap(
    initialCameraPosition: .new(target: _cam.center, zoom: _cam.zoom),
    onMapCreated: (c) {
      _controller = c;
      if (_cam.bounds == null) {
        _appliedSig = _cam.signature;
        if (_pendingFocusId case final id? when _cam.signature == 'focus:$id') {
          _lastFocusId = id;
          _pendingFocusId = null;
          _hasAutoCenteredLocation = true;
        } else if (_cam.signature.startsWith('location:')) {
          _hasAutoCenteredLocation = true;
        }
      } else {
        unawaited(_applyCamera(_cam, focusId: _pendingFocusId));
      }
    },
    onCameraMoveStarted: () {
      widget.onCameraActivity?.call(moving: true);
      if (_programmaticMoves == 0) {
        _userTookControl = true;
        widget.onFollowInterrupted?.call();
      }
    },
    onCameraIdle: () {
      if (_programmaticMoves > 0) _programmaticMoves--;
      widget.onCameraActivity?.call(moving: false);
    },
    markers: _markers(MediaQuery.devicePixelRatioOf(context)),
    polylines: _polylines,
    circles: _circles,
    padding: BayHopResponsive.mapCameraPaddingFor(context),
    style: _style,
    minMaxZoomPreference: const .new(2, 18),
    mapToolbarEnabled: false,
    myLocationButtonEnabled: false,
    webGestureHandling: .greedy,
    gestureRecognizers: _gestures,
    zoomControlsEnabled: false,
    compassEnabled: false,
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
  );
  Set<Marker> _markers(double dpr) => {
    for (final p in [..._locPins, ..._routePins, ..._placePins])
      if (_iconCache.iconFor(p.spec, dpr) case final icon?)
        Marker(
          markerId: .new(p.id),
          position: p.position,
          infoWindow: .new(title: p.title, snippet: p.subtitle),
          icon: icon,
          anchor: p.spec.anchor,
          zIndexInt: p.zIndexInt,
          onTap: p.onTap,
          consumeTapEvents: p.onTap != null,
        ),
  };
  Future<void> _applyCamera(MapCameraTarget t, {int? focusId}) async {
    final c = _controller;
    if (c == null || !t.shouldAnimate || _appliedSig == t.signature) return;
    _programmaticMoves++;
    try {
      await c.animateCamera(
        t.latLngOnly
            ? .newLatLng(t.center)
            : t.bounds == null
            ? .newLatLngZoom(t.center, t.zoom)
            : .newLatLngBounds(t.bounds!, 52),
      );
      _appliedSig = t.signature;
      if (focusId != null && t.signature == 'focus:$focusId') {
        _lastFocusId = focusId;
        if (_pendingFocusId == focusId) _pendingFocusId = null;
        _hasAutoCenteredLocation = true;
      } else if (t.signature.startsWith('location:') ||
          t.signature.startsWith('route:') ||
          t.signature.startsWith('places:')) {
        _hasAutoCenteredLocation = true;
      }
    } on Object {
      if (_programmaticMoves > 0) _programmaticMoves--;
      if (t.bounds != null) {
        _programmaticMoves++;
        try {
          await c.animateCamera(.newLatLngZoom(t.center, t.zoom));
          _appliedSig = t.signature;
          _hasAutoCenteredLocation = true;
        } on Object {
          if (_programmaticMoves > 0) _programmaticMoves--;
        }
      }
    }
  }

  _B? _blockingBanner() {
    final p = defaultTargetPlatform;
    if (!kIsWeb && p != .android && p != .iOS) {
      return _b(
        'Google Maps unsupported',
        'Interactive Google Maps are available on Android, iOS, and web.',
      );
    }
    if (googleMapsJavaScriptSdkRequired) {
      if (_key.trim().isEmpty) {
        return _b(
          'Google Maps API key missing',
          'Add GOOGLE_MAPS_API_KEY to your local run config to enable the map.',
        );
      }
      if (_jsError case final e?) {
        return ('Google Maps unavailable', e, false, 'Retry', _retryMapsJs);
      }
      if (!isGoogleMapsJavaScriptSdkReady) {
        return _b(
          'Loading Google Maps',
          'Preparing the interactive map.',
          true,
        );
      }
    }
    return _isWidgetTest
        ? _b(
            'Google Maps disabled in tests',
            'Map markers are still available through the overlay state.',
          )
        : null;
  }

  Future<void> _retryMapsJs() async => _startMapsJs(reset: true);
  void _startMapsJs({bool reset = false}) {
    if (reset) setState(() => _jsError = _jsFuture = null);
    if (_jsFuture != null || _isWidgetTest) return;
    unawaited(
      (_jsFuture = ensureGoogleMapsJavaScriptSdkLoaded(apiKey: _key)).then((e) {
        if (!mounted) return;
        setState(() {
          _jsError = e;
          if (e != null) _jsFuture = null;
        });
      }),
    );
  }

  _B _use(String t, String m) => (t, m, false, 'Use', widget.onRequestLocation);
  _B? _locationBanner(LocationSnapshot s) => switch (s.status) {
    .available => null,
    .idle => _use(
      'Location not shared',
      'Use current location to find nearby Bay Area transit.',
    ),
    .locating => _b('Locating', 'Finding the nearest transit stop.', true),
    .serviceDisabled => (
      'Location services are off',
      'Turn on location services or search by station name.',
      false,
      'Retry',
      widget.onRequestLocation,
    ),
    .permissionDenied => (
      'Location permission denied',
      'Search by station name or allow location access.',
      false,
      'Retry',
      widget.onRequestLocation,
    ),
    .permissionDeniedForever => _b(
      'Location permission denied',
      'Search by station name or update location permissions.',
    ),
    .unavailable => _use(
      'Location unavailable',
      s.message ?? 'Search by station name instead.',
    ),
  };
  Widget _buildBanner(_B b) {
    final (t, m, busy, act, fn) = b;
    final lead = busy
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2.2),
          )
        : const Icon(
            PhosphorIconsRegular.mapTrifold,
            size: 20,
            color: BayHopColors.ink,
          );
    final body = Column(
      crossAxisAlignment: .start,
      mainAxisSize: .min,
      spacing: 2,
      children: [
        Text(t, style: BayHopText.bold.copyWith(height: 1.2)),
        Text(
          m,
          maxLines: 2,
          overflow: .ellipsis,
          style: BayHopText.muted.copyWith(height: 1.25),
        ),
      ],
    );
    return Material(
      type: .transparency,
      child: BayHopSurface(
        radius: 14,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const .symmetric(horizontal: 14, vertical: 9),
            child: Row(
              spacing: 11,
              children: [
                lead,
                Expanded(child: body),
                if (fn != null)
                  TextButton(
                    onPressed: () => fn().ignore(),
                    child: Text(act ?? 'Use'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  bool get _isWidgetTest {
    var result = false;
    assert(() {
      result = '${WidgetsBinding.instance.runtimeType}'.contains(
        'TestWidgetsFlutterBinding',
      );
      return true;
    }(), 'Widget tests use static map fallback.');
    return result;
  }
}

typedef _B = (String, String, bool, String?, Future<void> Function()?);
_B _b(String t, String m, [bool busy = false]) => (t, m, busy, null, null);
