import 'dart:async';

import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/city_search_sheet.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_context_store.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/explore/game_progress_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/explore/preferences_sheet.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell/itinerary_sheet.dart';
import 'package:bayhop/shell/map_recenter_button.dart';
import 'package:bayhop/shell/shell_search_bar.dart';
import 'package:bayhop/shell/shell_sheet.dart';
import 'package:bayhop/shell/surface_motion.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

void _disp(ChangeNotifier c) => c.dispose();

class BayHopShellPage extends StatefulWidget {
  const BayHopShellPage({
    super.key,
    this.itineraryStore,
    this.placeOverlayController,
    this.locationController,
    this.transitModelClientBuilder,
    this.exploreModelClientBuilder,
    this.transitPlanner,
    this.currentTime,
    this.forecastClient,
    this.geocodingClient,
    this.reverseGeocodingClient,
    this.exploreContextStore,
    this.gameProgressStore,
    this.exploreSessionStore,
    this.directionsClient,
    this.liveDeparturesClient,
    this.placesClient,
  });
  final ItineraryStore? itineraryStore;
  final MapPlaceOverlayController? placeOverlayController;
  final UserLocationController? locationController;
  final TransitModelClientBuilder? transitModelClientBuilder;
  final TransitModelClientBuilder? exploreModelClientBuilder;
  final SavedItineraryTransitPlanner? transitPlanner;
  final DateTime Function()? currentTime;
  final OpenMeteoForecastClient? forecastClient;
  final OpenMeteoGeocodingClient? geocodingClient;
  final ReverseGeocodingClient? reverseGeocodingClient;
  final ExploreContextStore? exploreContextStore;
  final GameProgressStore? gameProgressStore;
  final ExploreSessionStore? exploreSessionStore;
  final DirectionsClient? directionsClient;
  final LiveDeparturesClient? liveDeparturesClient;
  final GooglePlacesClient? placesClient;
  @override
  State<BayHopShellPage> createState() => _BayHopShellPageState();
}

class _BayHopShellPageState extends State<BayHopShellPage>
    with WidgetsBindingObserver {
  BayHopShellPage get _w => widget;
  final _mapKey = GlobalKey<State>();
  final _follow = MapFollowController();
  final _route = ValueNotifier<MapRouteOverlay?>(null);
  final _itin = ItineraryController();
  final _focus = MapFocusController();
  final _mode = ValueNotifier<BayHopMode>(.transit);
  final _city = SelectedCityController();
  final _prefs = ExplorePreferencesController();
  final _text = TextEditingController();
  final _sheet = DraggableScrollableController();
  final _motion = SurfaceMotionController();
  late final UserLocationController _loc = _w.locationController ?? .new();
  late final MapPlaceOverlayController _o = _w.placeOverlayController ?? .new();
  late final OpenMeteoGeocodingClient _geo = _w.geocodingClient ?? .new();
  late final ReverseGeocodingClient _rg = _w.reverseGeocodingClient ?? .new();
  late final LiveDeparturesClient _live = _w.liveDeparturesClient ?? .new();
  late final GooglePlacesClient _places = _w.placesClient ?? .new();
  late final ItineraryStore _itinStore = _w.itineraryStore ?? .new();
  late final ExploreContextStore _ctxStore = _w.exploreContextStore ?? .new();
  late final GameProgressStore _gameStore = _w.gameProgressStore ?? .new();
  late final _games = GameProgressController(now: _w.currentTime);
  late final _dirs = DirectionsController(
    location: _loc,
    client: _w.directionsClient,
    currentTime: _w.currentTime,
  );
  late final _ctx = ExploreContextController(
    cityController: _city,
    preferencesController: _prefs,
    locationListenable: _loc,
    forecastClient: _w.forecastClient,
    gameProgress: _games,
    now: _w.currentTime,
  );
  late final _transit = TransitModeController(
    locationListenable: _loc,
    itineraryController: _itin,
    placeOverlayController: _o,
    modelClientBuilder: _w.transitModelClientBuilder,
    transitPlanner: _w.transitPlanner,
    directionsClient: _w.directionsClient,
    liveDeparturesClient: _live,
    placesClient: _places,
    currentTime: _w.currentTime,
  );
  late final _explore = ExploreModeController(
    location: _loc,
    itineraryController: _itin,
    placeOverlayController: _o,
    exploreContext: _ctx,
    placesClient: _places,
    directionsClient: _w.directionsClient,
    liveDeparturesClient: _live,
    currentTime: _w.currentTime,
    modelClientBuilder: _w.exploreModelClientBuilder,
    sessionStore: _w.exploreSessionStore,
  );
  final _ed = <Listenable>{};
  bool _loadingItin = true;
  bool _loadingExp = true;
  bool _applyingLoad = false;
  bool _recentering = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sheet.addListener(_motion.bumpSheetMotion);
    if (_w.locationController == null) {
      [_loc.refresh(), _loc.startTracking()].forEach(unawaited);
    }
    _focus.addListener(() {
      if (!_recentering && _focus.value != null) _follow.disable();
    });
    _transit.routeOverlay.addListener(() {
      if (_transit.routeOverlay.value != null) _follow.disable();
      _sync();
    });
    Listenable.merge([_dirs, _dirs.routeOverlay]).addListener(_sync);
    _itin.addListener(() {
      if (!_loadingItin) _g('save itinerary', _itinStore.save(_itin.value));
      _o.showSavedItineraryMarkers([
        for (final (i, s) in _itin.value.indexed)
          if (s.latitude case final a? when a.isFinite)
            if (s.longitude case final b? when b.isFinite)
              .new(
                id: s.localId,
                label: s.title,
                subtitle: s.category ?? s.address,
                coordinate: .new(latitude: a, longitude: b),
                kind: .savedItinerary,
                sequence: i + 1,
                googleMapsUri: s.googleMapsUri,
              ),
      ]);
    });
    _mode.addListener(() {
      _explore.isActive = _mode.value == .explore;
      if (_explore.isActive) unawaited(_ctx.ensureFreshWeather());
    });
    [_city, _prefs, _games].forEach(_onEdit);
    _g(
      'load itinerary',
      () async {
        final s = await _itinStore.load();
        if (mounted) _itin.replaceAll(s);
      }(),
      () {
        if (mounted) setState(() => _loadingItin = false);
      },
    );
    _g(
      'load explore state',
      () async {
        final (s, g) = (await _ctxStore.load(), await _gameStore.load());
        if (!mounted) return;
        _applyingLoad = true;
        final ed = _ed.contains;
        if (g != null && !ed(_games)) _games.restore(g);
        if (s != null && !ed(_prefs)) _prefs.value = s.preferences;
        final c = s?.city;
        if (c != null && !c.isApproximate && !ed(_city)) _city.value = c;
      }(),
      () {
        _applyingLoad = _loadingExp = false;
        if (!mounted) return;
        if (_ed.contains(_games)) {
          _g('save games', _gameStore.save(_games.value));
        }
        if (_ed.contains(_city) || _ed.contains(_prefs)) {
          final c = (_city.value?.isApproximate ?? false) ? null : _city.value;
          _g(
            'save ctx',
            _ctxStore.save(.new(city: c, preferences: _prefs.value)),
          );
        }
        if (_city.value != null) return;
        _loc.addListener(_defaultCity);
        unawaited(_defaultCity());
      },
    );
  }

  void _onEdit(Listenable l) => l.addListener(() {
    if (!_applyingLoad) _ed.add(l);
    if (_loadingExp) return;
    if (l == _games) return _g('save games', _gameStore.save(_games.value));
    final c = (_city.value?.isApproximate ?? false) ? null : _city.value;
    _g('save ctx', _ctxStore.save(.new(city: c, preferences: _prefs.value)));
  });
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (_w.locationController != null || s == .inactive) return;
    s == .resumed ? unawaited(_loc.startTracking()) : _loc.stopTracking();
  }

  void _sync() => _route.value = _dirs.isOpen
      ? _dirs.routeOverlay.value
      : _transit.routeOverlay.value;
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _loc.removeListener(_defaultCity);
    _transit.dispose();
    [_explore, _ctx, _city, _prefs, _games, _itin, _focus].forEach(_disp);
    [_follow, _dirs, _route, _mode, _text, _sheet, _motion].forEach(_disp);
    if (_w.placeOverlayController == null) _o.dispose();
    if (_w.locationController == null) _loc.dispose();
    if (_w.geocodingClient == null) _geo.close();
    if (_w.reverseGeocodingClient == null) _rg.close();
    if (_w.liveDeparturesClient == null) _live.close();
    if (_w.placesClient == null) _places.close();
    super.dispose();
  }

  void _g(String w, Future<void> f, [VoidCallback? d]) => unawaited(
    f
        .catchError((Object e, StackTrace s) {
          debugPrint('Failed to $w: $e');
          debugPrintStack(stackTrace: s);
        })
        .whenComplete(() => d?.call()),
  );
  Future<void> _defaultCity() async {
    final c = _loc.value.fix?.coordinate;
    if (c == null || _city.value != null) return;
    _loc.removeListener(_defaultCity);
    final p = await _rg.lookup(latitude: c.latitude, longitude: c.longitude);
    if (!mounted || _city.value != null) return;
    final l = p?.bestCityLabel;
    _city.value = .new(
      name: l ?? 'Your area',
      countryCode: p?.countryCode,
      latitude: c.latitude,
      longitude: c.longitude,
      isApproximate: l == null,
    );
  }

  void _act(double t, VoidCallback f) {
    f();
    if (!_sheet.isAttached || _sheet.size >= t - 0.01) return;
    const d = Duration(milliseconds: 340);
    unawaited(_sheet.animateTo(t, duration: d, curve: Curves.easeOutCubic));
  }

  void _toTransit(VoidCallback f) => _act(ShellSheet.midSize, () {
    _dirs.close();
    _mode.value = .transit;
    f();
  });
  void _sendTransit(String q) => _toTransit(() => _transit.sendMessage(q));
  void _routeStops([List<ItineraryStop>? s]) => (s ?? _itin.value).isEmpty
      ? null
      : _toTransit(() => unawaited(_transit.routeSavedItinerary(stops: s)));
  void _openExplore(String q, {bool weather = false}) =>
      _act(ShellSheet.fullSize, () {
        _dirs.close();
        if (weather) unawaited(_ctx.ensureFreshWeather());
        _explore.sendMessage(q);
        _mode.value = .explore;
      });
  void _sendCurrent(String text) {
    final q = text.trim();
    if (q.isEmpty) return;
    _mode.value == .transit ? _sendTransit(q) : _openExplore(q, weather: true);
    _text.clear();
    FocusScope.of(context).unfocus();
  }

  void _dir(String l, String? s, LocationCoordinate c) =>
      _act(ShellSheet.midSize, () {
        _follow.disable();
        _dirs.open(.new(label: l, subtitle: s, coordinate: c));
      });
  Future<void> _requestLocation() async {
    await _loc.refresh();
    if (!mounted || !_loc.value.hasLocation || _loc.isTracking) return;
    if (_w.locationController == null) unawaited(_loc.startTracking());
  }

  Future<void> _rec() async {
    if (_follow.value) return _follow.disable();
    await _requestLocation();
    if (!mounted || _loc.value.fix == null) return;
    _recentering = true;
    try {
      _focus.focus(_loc.value.fix!.coordinate, zoom: 14);
      _follow.enable();
    } finally {
      _recentering = false;
    }
  }

  Widget _web(Widget c) => PointerInterceptor(
    intercepting: kIsWeb,
    child: RepaintBoundary(child: c),
  );
  @override
  Widget build(BuildContext context) {
    if (_loadingItin) {
      const k = ValueKey('itinerary-loading-indicator');
      const b = Center(
        child: Column(
          mainAxisSize: .min,
          spacing: 16,
          children: [
            BayHopWordmark(markSize: 32),
            SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(key: k, strokeWidth: 2),
            ),
          ],
        ),
      );
      return const Scaffold(backgroundColor: BayHopColors.bgTop, body: b);
    }
    Widget c = LayoutBuilder(builder: _layout);
    c = BayHopSurfaceMotionScope(motion: _motion, child: c);
    c = Scaffold(resizeToAvoidBottomInset: false, body: c);
    c = PlacesScope(client: _places, child: c);
    c = LiveDeparturesScope(client: _live, child: c);
    c = GameProgressScope(controller: _games, child: c);
    c = ExploreContextScope(controller: _ctx, child: c);
    c = ItineraryScope(controller: _itin, child: c);
    c = MapPlaceOverlayScope(controller: _o, child: c);
    return MapFocusScope(controller: _focus, child: c);
  }

  Widget _layout(BuildContext context, BoxConstraints box) {
    final wide = box.maxWidth >= BayHopResponsive.tabletMin;
    final top = MediaQuery.paddingOf(context).top + 12;
    final side = wide ? 16.0 : BayHopResponsive.sidePaddingFor(context);
    final tr = TransitSheetContent(
      controller: _transit,
      locationController: _loc,
      onSuggestion: _sendTransit,
      onRouteSavedItinerary: _routeStops,
      onOpenExplore: _openExplore,
      onViewItinerary: _openItinerary,
      cityListenable: _city,
    );
    final ex = ExploreSheetContent(
      controller: _explore,
      onSend: _openExplore,
      onViewItinerary: _openItinerary,
      onStartNavigation: _routeStops,
      gameProgress: _games,
      cityListenable: _city,
      onEditCity: _openCityPicker,
      onEditPreferences: () => showExplorePreferencesSheet(
        context,
        controller: _prefs,
        gameProgress: _games,
      ),
    );
    final sheet = ValueListenableBuilder(
      valueListenable: _dirs,
      builder: (_, dir, _) {
        final ov = dir == null
            ? null
            : DirectionsSheetContent(
                controller: _dirs,
                onClose: _dirs.close,
                onAskAbout: (l) {
                  _dirs.close();
                  final c = _city.value?.name.trim() ?? '';
                  _openExplore('Tell me about $l${c.isEmpty ? '' : ' in $c'}');
                },
                onRequestLocation: _requestLocation,
                currentTime: _w.currentTime,
              );
        final p = ShellPanel(
          mode: _mode,
          onModeChanged: (m) => _mode.value = m,
          transitContent: tr,
          exploreContent: ex,
          overlayContent: ov,
        );
        return wide ? p : p.toSheet(_sheet);
      },
    );
    final sb = ListenableBuilder(
      listenable: Listenable.merge([
        _mode,
        _transit.state,
        _transit.isPlanning,
        _explore.state,
      ]),
      builder: (_, _) {
        final busy = _mode.value == .transit
            ? _transit.state.value.isWaiting || _transit.isPlanning.value
            : _explore.state.value.isWaiting;
        return ShellSearchBar(
          controller: _text,
          mode: _mode.value,
          isProcessing: busy,
          onSend: _sendCurrent,
          onRouteSavedItinerary: _routeStops,
          locationController: _loc,
          itineraryController: _itin,
          cityListenable: _city,
          onPickCity: _openCityPicker,
        );
      },
    );
    final search = _web(sb);
    final b = ItineraryBadge(controller: _itin, onTap: _openItinerary);
    final r = ValueListenableBuilder(
      valueListenable: _follow,
      builder: (_, a, _) => MapRecenterButton(isActive: a, onPressed: _rec),
    );
    final col = Column(crossAxisAlignment: .end, spacing: 10, children: [r, b]);
    final map = GoogleMapBackground(
      key: _mapKey,
      location: _loc,
      onRequestLocation: _requestLocation,
      routeOverlayListenable: _route,
      placeOverlayListenable: _o,
      focusListenable: _focus,
      followListenable: _follow,
      onFollowInterrupted: _follow.disable,
      onPlaceMarkerTap: (m) => _dir(m.label, m.subtitle, m.coordinate),
      onCameraActivity: _motion.setCameraMoving,
    );
    const sbW = BayHopResponsive.desktopSidebarWidth;
    return Stack(
      children: [
        Positioned.fill(child: RepaintBoundary(child: map)),
        if (!wide) Positioned(top: top + 64, right: side, child: _web(col)),
        if (wide)
          Positioned(
            left: 16,
            top: top + 62,
            bottom: 16,
            width: sbW,
            child: sheet,
          )
        else
          sheet,
        if (wide) Positioned(top: top, right: side, child: _web(col)),
        if (wide)
          Positioned(left: 16, top: top, width: sbW, child: search)
        else
          Positioned(top: top, left: side, right: side, child: search),
      ],
    );
  }

  Future<void> _openItinerary() => showItinerarySheet(
    context,
    controller: _itin,
    mapFocus: _focus,
    onRoute: _routeStops,
    onDirections: (s) {
      final (a, b) = (s.latitude, s.longitude);
      if (a == null || b == null) return;
      _dir(s.title, s.address ?? s.category, .new(latitude: a, longitude: b));
    },
  );
  Future<void> _openCityPicker() => showCitySearchSheet(
    context,
    cityController: _city,
    geocodingClient: _geo,
    reverseGeocodingClient: _rg,
    location: _loc,
  );
}
