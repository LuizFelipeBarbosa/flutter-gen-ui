import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/city_search_sheet.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_context_store.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/explore/game_progress_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/explore/preferences_sheet.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/shell/itinerary_badge.dart';
import 'package:bayhop/shell/itinerary_sheet.dart';
import 'package:bayhop/shell/map_recenter_button.dart';
import 'package:bayhop/shell/shell_search_bar.dart';
import 'package:bayhop/shell/shell_sheet.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// The map-first shell: one full-bleed map, one floating search pill, one
/// draggable sheet hosting Transit and Explore as modes, and a floating
/// itinerary badge — Apple Maps style, no bottom navigation bar.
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
    this.directionsClient,
  });

  final ItineraryStore? itineraryStore;
  final MapPlaceOverlayController? placeOverlayController;
  final UserLocationController? locationController;
  final TransitModelClientBuilder? transitModelClientBuilder;
  final TransitModelClientBuilder? exploreModelClientBuilder;
  final SavedItineraryTransitPlanner? transitPlanner;
  final DateTime Function()? currentTime;

  /// Weather source for the explore context; injectable for tests.
  final OpenMeteoForecastClient? forecastClient;

  /// City search source for the explore city picker; injectable for tests.
  final OpenMeteoGeocodingClient? geocodingClient;

  /// Coords-to-city fallback for the default explore city.
  final ReverseGeocodingClient? reverseGeocodingClient;

  /// Persistence for the selected city and explore preferences.
  final ExploreContextStore? exploreContextStore;

  /// Persistence for game checkpoints and earned badges.
  final GameProgressStore? gameProgressStore;

  /// Walk/drive/transit routing for the tap-a-place directions card;
  /// injectable for tests.
  final DirectionsClient? directionsClient;

  @override
  State<BayHopShellPage> createState() => _BayHopShellPageState();
}

class _BayHopShellPageState extends State<BayHopShellPage>
    with WidgetsBindingObserver {
  late final UserLocationController _locationController =
      widget.locationController ?? UserLocationController();
  late final bool _ownsLocationController = widget.locationController == null;
  final MapFollowController _followController = MapFollowController();
  late final DirectionsController _directionsController = DirectionsController(
    location: _locationController,
    client: widget.directionsClient,
    currentTime: widget.currentTime,
  );

  /// What the map draws: the directions route while its card is open,
  /// otherwise the transit journey overlay.
  final ValueNotifier<MapRouteOverlay?> _activeRouteOverlay =
      ValueNotifier<MapRouteOverlay?>(null);
  late final ItineraryController _itineraryController = ItineraryController();
  late final MapPlaceOverlayController _placeOverlayController =
      widget.placeOverlayController ?? MapPlaceOverlayController();
  late final bool _ownsPlaceOverlayController =
      widget.placeOverlayController == null;
  late final ItineraryStore _itineraryStore =
      widget.itineraryStore ?? ItineraryStore();
  late final MapFocusController _mapFocusController = MapFocusController();
  late final ValueNotifier<BayHopMode> _mode = ValueNotifier(
    BayHopMode.transit,
  );

  late final SelectedCityController _cityController = SelectedCityController();
  late final ExplorePreferencesController _preferencesController =
      ExplorePreferencesController();
  late final GameProgressController _gameProgressController =
      GameProgressController(now: widget.currentTime);
  late final ExploreContextStore _exploreContextStore =
      widget.exploreContextStore ?? ExploreContextStore();
  late final GameProgressStore _gameProgressStore =
      widget.gameProgressStore ?? GameProgressStore();
  late final OpenMeteoGeocodingClient _geocodingClient =
      widget.geocodingClient ?? OpenMeteoGeocodingClient();
  late final bool _ownsGeocodingClient = widget.geocodingClient == null;
  late final ExploreContextController _exploreContext =
      ExploreContextController(
        cityController: _cityController,
        preferencesController: _preferencesController,
        locationListenable: _locationController,
        forecastClient: widget.forecastClient,
        gameProgress: _gameProgressController,
        now: widget.currentTime,
      );

  late final TransitModeController _transitController = TransitModeController(
    locationListenable: _locationController,
    itineraryController: _itineraryController,
    placeOverlayController: _placeOverlayController,
    modelClientBuilder: widget.transitModelClientBuilder,
    transitPlanner: widget.transitPlanner,
    directionsClient: widget.directionsClient,
    currentTime: widget.currentTime,
  );
  // Listener registration order between _exploreContext and the mode
  // controller is incidental: both city listeners run in the same
  // synchronous notification dispatch, and the CITY CHANGED note is only
  // consumed later by the queued model turn.
  late final ExploreModeController _exploreController = ExploreModeController(
    locationListenable: _locationController,
    itineraryController: _itineraryController,
    placeOverlayController: _placeOverlayController,
    exploreContext: _exploreContext,
    currentTime: widget.currentTime,
    modelClientBuilder: widget.exploreModelClientBuilder,
  );

  final _textController = TextEditingController();
  final _sheetController = DraggableScrollableController();
  bool _isLoadingItinerary = true;
  bool _isLoadingExploreState = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // An injected controller may carry a seeded snapshot (tests); only
    // kick off a real fix (and the live stream) for the controller this
    // shell owns.
    if (_ownsLocationController) {
      unawaited(_locationController.refresh());
      unawaited(_locationController.startTracking());
    }
    // Selecting a journey frames its route; follow mode would fight that.
    _transitController.routeOverlay.addListener(_disableFollowOnRouteOverlay);
    _transitController.routeOverlay.addListener(_syncActiveRouteOverlay);
    _directionsController
      ..addListener(_syncActiveRouteOverlay)
      ..routeOverlay.addListener(_syncActiveRouteOverlay);
    _syncActiveRouteOverlay();
    _itineraryController
      ..addListener(_persistItinerary)
      ..addListener(_syncSavedItineraryMarkers);
    _mode.addListener(_syncExploreActive);
    _cityController.addListener(_persistExploreContext);
    _preferencesController.addListener(_persistExploreContext);
    _gameProgressController.addListener(_persistGameProgress);
    unawaited(_loadItinerary());
    unawaited(_loadExploreState());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_ownsLocationController) return;
    switch (state) {
      case AppLifecycleState.resumed:
        unawaited(_locationController.startTracking());
      case AppLifecycleState.inactive:
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _locationController.stopTracking();
    }
  }

  void _disableFollowOnRouteOverlay() {
    if (_transitController.routeOverlay.value != null) {
      _followController.disable();
    }
  }

  void _syncActiveRouteOverlay() {
    _activeRouteOverlay.value = _directionsController.isOpen
        ? _directionsController.routeOverlay.value
        : _transitController.routeOverlay.value;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _transitController.routeOverlay
      ..removeListener(_disableFollowOnRouteOverlay)
      ..removeListener(_syncActiveRouteOverlay);
    _directionsController
      ..removeListener(_syncActiveRouteOverlay)
      ..routeOverlay.removeListener(_syncActiveRouteOverlay);
    _itineraryController
      ..removeListener(_persistItinerary)
      ..removeListener(_syncSavedItineraryMarkers);
    _mode.removeListener(_syncExploreActive);
    _cityController.removeListener(_persistExploreContext);
    _preferencesController.removeListener(_persistExploreContext);
    _gameProgressController.removeListener(_persistGameProgress);
    _locationController.removeListener(_defaultCityFromLocation);
    _transitController.dispose();
    _exploreController.dispose();
    _exploreContext.dispose();
    _cityController.dispose();
    _preferencesController.dispose();
    _gameProgressController.dispose();
    _itineraryController.dispose();
    if (_ownsPlaceOverlayController) _placeOverlayController.dispose();
    if (_ownsLocationController) _locationController.dispose();
    if (_ownsGeocodingClient) _geocodingClient.close();
    _mapFocusController.dispose();
    _followController.dispose();
    _directionsController.dispose();
    _activeRouteOverlay.dispose();
    _mode.dispose();
    _textController.dispose();
    _sheetController.dispose();
    super.dispose();
  }

  Future<void> _loadItinerary() async {
    try {
      final stops = await _itineraryStore.load();
      if (!mounted) return;

      _itineraryController.replaceAll(stops);
    } on Object catch (error, stackTrace) {
      debugPrint('Failed to load itinerary: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      if (mounted) {
        setState(() => _isLoadingItinerary = false);
      }
    }
  }

  void _persistItinerary() {
    if (_isLoadingItinerary) return;
    unawaited(
      _itineraryStore.save(_itineraryController.value).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint('Failed to save itinerary: $error');
        debugPrintStack(stackTrace: stackTrace);
      }),
    );
  }

  Future<void> _loadExploreState() async {
    try {
      final stored = await _exploreContextStore.load();
      final games = await _gameProgressStore.load();
      if (!mounted) return;

      if (games != null) _gameProgressController.restore(games);
      if (stored != null) {
        _preferencesController.value = stored.preferences;
        // An approximate (location-derived) city is a live fallback, not a
        // user choice — never restore one, so Explore keeps following the
        // user's actual location until they pick a city explicitly.
        final storedCity = stored.city;
        if (storedCity != null && !storedCity.isApproximate) {
          _cityController.value = storedCity;
        }
      }
    } on Object catch (error, stackTrace) {
      debugPrint('Failed to load explore state: $error');
      debugPrintStack(stackTrace: stackTrace);
    } finally {
      _isLoadingExploreState = false;
      // No stored city: derive a default from the user's location once a
      // fix arrives.
      if (mounted && _cityController.value == null) {
        _locationController.addListener(_defaultCityFromLocation);
        _defaultCityFromLocation();
      }
    }
  }

  void _persistExploreContext() {
    if (_isLoadingExploreState) return;
    final city = _cityController.value;
    unawaited(
      _exploreContextStore
          .save(
            StoredExploreContext(
              // Approximate cities are re-derived from location each launch.
              city: (city?.isApproximate ?? false) ? null : city,
              preferences: _preferencesController.value,
            ),
          )
          .catchError((Object error, StackTrace stackTrace) {
            debugPrint('Failed to save explore context: $error');
            debugPrintStack(stackTrace: stackTrace);
          }),
    );
  }

  void _persistGameProgress() {
    if (_isLoadingExploreState) return;
    unawaited(
      _gameProgressStore.save(_gameProgressController.value).catchError((
        Object error,
        StackTrace stackTrace,
      ) {
        debugPrint('Failed to save game progress: $error');
        debugPrintStack(stackTrace: stackTrace);
      }),
    );
  }

  bool _isResolvingDefaultCity = false;

  /// Derives the default explore city from the user's fix by reverse
  /// geocoding, labelling it "Your area" when no city name resolves. Never
  /// invents a name; with no fix at all the city stays unselected and the
  /// model asks.
  void _defaultCityFromLocation() {
    final fix = _locationController.value.fix;
    if (fix == null || _cityController.value != null) return;
    if (_isResolvingDefaultCity) return;
    _isResolvingDefaultCity = true;
    _locationController.removeListener(_defaultCityFromLocation);

    unawaited(() async {
      final client = widget.reverseGeocodingClient ?? ReverseGeocodingClient();
      try {
        final place = await client.lookup(
          latitude: fix.coordinate.latitude,
          longitude: fix.coordinate.longitude,
        );
        if (!mounted || _cityController.value != null) return;
        _cityController.value = SelectedCity(
          name: place?.bestCityLabel ?? 'Your area',
          countryCode: place?.countryCode,
          latitude: fix.coordinate.latitude,
          longitude: fix.coordinate.longitude,
          isApproximate: place?.bestCityLabel == null,
        );
      } finally {
        if (widget.reverseGeocodingClient == null) client.close();
        _isResolvingDefaultCity = false;
      }
    }());
  }

  void _syncExploreActive() {
    final isExplore = _mode.value == BayHopMode.explore;
    _exploreController.isActive = isExplore;
    if (isExplore) unawaited(_exploreContext.ensureFreshWeather());
  }

  void _syncSavedItineraryMarkers() {
    final markers = <MapPlaceMarker>[];
    final stops = _itineraryController.value;
    for (var index = 0; index < stops.length; index++) {
      final stop = stops[index];
      final latitude = stop.latitude;
      final longitude = stop.longitude;
      if (latitude == null || longitude == null) continue;
      if (!latitude.isFinite || !longitude.isFinite) continue;

      markers.add(
        MapPlaceMarker(
          id: stop.localId,
          label: stop.title,
          subtitle: stop.category ?? stop.address,
          coordinate: LocationCoordinate(
            latitude: latitude,
            longitude: longitude,
          ),
          kind: MapPlaceMarkerKind.savedItinerary,
          sequence: index + 1,
          googleMapsUri: stop.googleMapsUri,
        ),
      );
    }

    _placeOverlayController.showSavedItineraryMarkers(markers);
  }

  // -----------------------------------------------------------------------
  // Actions
  // -----------------------------------------------------------------------

  void _sendCurrent(String text) {
    final request = text.trim();
    if (request.isEmpty) return;

    switch (_mode.value) {
      case BayHopMode.transit:
        _transitController.sendMessage(request);
        _expandSheet(ShellSheet.midSize);
      case BayHopMode.explore:
        // Warm the weather cache so the NEXT turn's context stays fresh;
        // this turn uses whatever is already cached.
        unawaited(_exploreContext.ensureFreshWeather());
        _exploreController.sendMessage(request);
        _expandSheet(ShellSheet.fullSize);
    }
    _textController.clear();
    FocusScope.of(context).unfocus();
  }

  void _sendTransit(String text) {
    _mode.value = BayHopMode.transit;
    _transitController.sendMessage(text);
    _expandSheet(ShellSheet.midSize);
  }

  void _openExplore(String query) {
    _mode.value = BayHopMode.explore;
    _exploreController.sendMessage(query);
    _expandSheet(ShellSheet.fullSize);
  }

  void _routeItineraryInTransit() {
    if (_itineraryController.value.isEmpty) return;
    _mode.value = BayHopMode.transit;
    unawaited(_transitController.routeSavedItinerary());
    _expandSheet(ShellSheet.midSize);
  }

  /// Routes explore-generated stops in Transit mode WITHOUT saving them to
  /// the itinerary — save and navigate stay orthogonal actions.
  void _startNavigationStops(List<ItineraryStop> stops) {
    if (stops.isEmpty) return;
    _mode.value = BayHopMode.transit;
    unawaited(_transitController.routeSavedItinerary(stops: stops));
    _expandSheet(ShellSheet.midSize);
  }

  void _openItinerary() {
    unawaited(
      showItinerarySheet(
        context,
        controller: _itineraryController,
        mapFocus: _mapFocusController,
        onRoute: _routeItineraryInTransit,
        onDirections: _openDirectionsToStop,
      ),
    );
  }

  void _openDirections(DirectionsPlace place) {
    _followController.disable();
    _directionsController.open(place);
    _expandSheet(ShellSheet.midSize);
  }

  void _openDirectionsToPlaceMarker(MapPlaceMarker marker) {
    _openDirections(
      DirectionsPlace(
        label: marker.label,
        subtitle: marker.subtitle,
        coordinate: marker.coordinate,
      ),
    );
  }

  void _openDirectionsToStop(ItineraryStop stop) {
    final latitude = stop.latitude;
    final longitude = stop.longitude;
    if (latitude == null || longitude == null) return;

    _openDirections(
      DirectionsPlace(
        label: stop.title,
        subtitle: stop.address ?? stop.category,
        coordinate: LocationCoordinate(
          latitude: latitude,
          longitude: longitude,
        ),
      ),
    );
  }

  void _openCityPicker() {
    unawaited(
      showCitySearchSheet(
        context,
        cityController: _cityController,
        geocodingClient: _geocodingClient,
        reverseGeocodingClient: widget.reverseGeocodingClient,
        location: _locationController,
      ),
    );
  }

  void _openPreferences() {
    unawaited(
      showExplorePreferencesSheet(
        context,
        controller: _preferencesController,
        gameProgress: _gameProgressController,
      ),
    );
  }

  Future<void> _recenter() async {
    if (_followController.value) {
      _followController.disable();
      return;
    }

    await _locationController.refresh();
    final fix = _locationController.value.fix;
    if (fix == null) return;
    _mapFocusController.focus(fix.coordinate, zoom: 14);
    _followController.enable();
  }

  void _expandSheet(double target) {
    if (!_sheetController.isAttached) return;
    if (_sheetController.size < target - 0.01) {
      unawaited(
        _sheetController.animateTo(
          target,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  // -----------------------------------------------------------------------
  // Build
  // -----------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_isLoadingItinerary) {
      return const Scaffold(
        backgroundColor: BayHopColors.bgTop,
        body: Center(
          child: CircularProgressIndicator(
            key: ValueKey('itinerary-loading-indicator'),
          ),
        ),
      );
    }

    return MapPlaceOverlayScope(
      controller: _placeOverlayController,
      child: ItineraryScope(
        controller: _itineraryController,
        child: ExploreContextScope(
          controller: _exploreContext,
          child: GameProgressScope(
            controller: _gameProgressController,
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              body: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide =
                      constraints.maxWidth >= BayHopResponsive.tabletMin;
                  return isWide ? _buildWide(context) : _buildPhone(context);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhone(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;
    final sidePadding = BayHopResponsive.sidePaddingFor(context);

    return Stack(
      children: [
        Positioned.fill(child: _buildMap()),
        ValueListenableBuilder<DirectionsState?>(
          valueListenable: _directionsController,
          builder: (context, directionsState, _) {
            return ShellSheet(
              sheetController: _sheetController,
              mode: _mode,
              onModeChanged: (mode) => _mode.value = mode,
              transitContent: _buildTransitContent(),
              exploreContent: _buildExploreContent(),
              overlayContent: _buildDirectionsOverlay(directionsState),
            );
          },
        ),
        Positioned(
          top: topInset + 12 + 54 + 10,
          right: sidePadding,
          child: PointerInterceptor(
            intercepting: kIsWeb,
            child: _buildFloatingControls(),
          ),
        ),
        Positioned(
          top: topInset + 12,
          left: sidePadding,
          right: sidePadding,
          child: PointerInterceptor(
            intercepting: kIsWeb,
            child: _buildSearchBar(),
          ),
        ),
      ],
    );
  }

  Widget _buildWide(BuildContext context) {
    final topInset = MediaQuery.of(context).padding.top;

    return Stack(
      children: [
        Positioned.fill(child: _buildMap()),
        Positioned(
          left: 16,
          top: topInset + 12,
          bottom: 16,
          width: 420,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PointerInterceptor(
                intercepting: kIsWeb,
                child: _buildSearchBar(),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ValueListenableBuilder<DirectionsState?>(
                  valueListenable: _directionsController,
                  builder: (context, directionsState, _) {
                    return ShellPanel(
                      mode: _mode,
                      onModeChanged: (mode) => _mode.value = mode,
                      transitContent: _buildTransitContent(),
                      exploreContent: _buildExploreContent(),
                      overlayContent: _buildDirectionsOverlay(directionsState),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: topInset + 12,
          right: 16,
          child: PointerInterceptor(
            intercepting: kIsWeb,
            child: _buildFloatingControls(),
          ),
        ),
      ],
    );
  }

  Widget _buildMap() {
    return GoogleMapBackground(
      location: _locationController,
      onRequestLocation: _locationController.refresh,
      routeOverlayListenable: _activeRouteOverlay,
      placeOverlayListenable: _placeOverlayController,
      focusListenable: _mapFocusController,
      followListenable: _followController,
      onFollowInterrupted: _followController.disable,
      onPlaceMarkerTap: _openDirectionsToPlaceMarker,
    );
  }

  /// Non-null while a directions session is open; replaces the sheet's
  /// header + mode content.
  Widget? _buildDirectionsOverlay(DirectionsState? state) {
    if (state == null) return null;
    return DirectionsSheetContent(
      controller: _directionsController,
      onClose: _directionsController.close,
      onRequestLocation: _locationController.refresh,
      currentTime: widget.currentTime,
    );
  }

  Widget _buildSearchBar() {
    return ValueListenableBuilder<BayHopMode>(
      valueListenable: _mode,
      builder: (context, mode, _) {
        final activeState = mode == BayHopMode.transit
            ? _transitController.state
            : _exploreController.state;
        return ValueListenableBuilder<GenUiSessionState>(
          valueListenable: activeState,
          builder: (context, state, _) {
            return ShellSearchBar(
              controller: _textController,
              mode: mode,
              isProcessing: state.isWaiting,
              onSend: _sendCurrent,
              onRouteSavedItinerary: _routeItineraryInTransit,
              locationController: _locationController,
              itineraryController: _itineraryController,
              cityListenable: _cityController,
              onPickCity: _openCityPicker,
            );
          },
        );
      },
    );
  }

  Widget _buildFloatingControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        ItineraryBadge(
          controller: _itineraryController,
          onTap: _openItinerary,
        ),
        const SizedBox(height: 10),
        ValueListenableBuilder<bool>(
          valueListenable: _followController,
          builder: (context, isFollowing, _) {
            return MapRecenterButton(
              isActive: isFollowing,
              onPressed: () => unawaited(_recenter()),
            );
          },
        ),
      ],
    );
  }

  Widget _buildTransitContent() {
    return TransitSheetContent(
      controller: _transitController,
      locationController: _locationController,
      onSuggestion: _sendTransit,
      onRouteSavedItinerary: _routeItineraryInTransit,
      onOpenExplore: _openExplore,
      onViewItinerary: _openItinerary,
      cityListenable: _cityController,
    );
  }

  Widget _buildExploreContent() {
    return ExploreSheetContent(
      controller: _exploreController,
      onSend: _openExplore,
      onViewItinerary: _openItinerary,
      onStartNavigation: _startNavigationStops,
      gameProgress: _gameProgressController,
      cityListenable: _cityController,
      onEditCity: _openCityPicker,
      onEditPreferences: _openPreferences,
    );
  }
}
