import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/explore/itinerary_store.dart';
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
  });

  final ItineraryStore? itineraryStore;
  final MapPlaceOverlayController? placeOverlayController;
  final UserLocationController? locationController;
  final TransitModelClientBuilder? transitModelClientBuilder;
  final TransitModelClientBuilder? exploreModelClientBuilder;
  final SavedItineraryTransitPlanner? transitPlanner;
  final DateTime Function()? currentTime;

  @override
  State<BayHopShellPage> createState() => _BayHopShellPageState();
}

class _BayHopShellPageState extends State<BayHopShellPage> {
  late final UserLocationController _locationController =
      widget.locationController ?? UserLocationController();
  late final bool _ownsLocationController = widget.locationController == null;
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

  late final TransitModeController _transitController = TransitModeController(
    locationListenable: _locationController,
    itineraryController: _itineraryController,
    placeOverlayController: _placeOverlayController,
    modelClientBuilder: widget.transitModelClientBuilder,
    transitPlanner: widget.transitPlanner,
    currentTime: widget.currentTime,
  );
  late final ExploreModeController _exploreController = ExploreModeController(
    locationListenable: _locationController,
    itineraryController: _itineraryController,
    placeOverlayController: _placeOverlayController,
    modelClientBuilder: widget.exploreModelClientBuilder,
  );

  final _textController = TextEditingController();
  final _sheetController = DraggableScrollableController();
  bool _isLoadingItinerary = true;

  @override
  void initState() {
    super.initState();
    // An injected controller may carry a seeded snapshot (tests); only
    // kick off a real fix for the controller this shell owns.
    if (_ownsLocationController) unawaited(_locationController.refresh());
    _itineraryController
      ..addListener(_persistItinerary)
      ..addListener(_syncSavedItineraryMarkers);
    unawaited(_loadItinerary());
  }

  @override
  void dispose() {
    _itineraryController
      ..removeListener(_persistItinerary)
      ..removeListener(_syncSavedItineraryMarkers);
    _transitController.dispose();
    _exploreController.dispose();
    _itineraryController.dispose();
    if (_ownsPlaceOverlayController) _placeOverlayController.dispose();
    if (_ownsLocationController) _locationController.dispose();
    _mapFocusController.dispose();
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
        _expandSheet(ShellSheet.halfSize);
      case BayHopMode.explore:
        _exploreController.sendMessage(request);
        _expandSheet(ShellSheet.fullSize);
    }
    _textController.clear();
    FocusScope.of(context).unfocus();
  }

  void _sendTransit(String text) {
    _mode.value = BayHopMode.transit;
    _transitController.sendMessage(text);
    _expandSheet(ShellSheet.halfSize);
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
    _expandSheet(ShellSheet.halfSize);
  }

  void _openItinerary() {
    unawaited(
      showItinerarySheet(
        context,
        controller: _itineraryController,
        mapFocus: _mapFocusController,
        onRoute: _routeItineraryInTransit,
      ),
    );
  }

  Future<void> _recenter() async {
    await _locationController.refresh();
    final fix = _locationController.value.fix;
    if (fix == null) return;
    _mapFocusController.focus(fix.coordinate, zoom: 14);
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
        child: Scaffold(
          resizeToAvoidBottomInset: false,
          body: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= BayHopResponsive.tabletMin;
              return isWide ? _buildWide(context) : _buildPhone(context);
            },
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
        ShellSheet(
          sheetController: _sheetController,
          mode: _mode,
          onModeChanged: (mode) => _mode.value = mode,
          transitContent: _buildTransitContent(),
          exploreContent: _buildExploreContent(),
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
                child: ShellPanel(
                  mode: _mode,
                  onModeChanged: (mode) => _mode.value = mode,
                  transitContent: _buildTransitContent(),
                  exploreContent: _buildExploreContent(),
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
      routeOverlayListenable: _transitController.routeOverlay,
      placeOverlayListenable: _placeOverlayController,
      focusListenable: _mapFocusController,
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
        MapRecenterButton(
          onPressed: () => unawaited(_recenter()),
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
    );
  }

  Widget _buildExploreContent() {
    return ExploreSheetContent(
      controller: _exploreController,
      onSend: _openExplore,
      onViewItinerary: _openItinerary,
    );
  }
}
