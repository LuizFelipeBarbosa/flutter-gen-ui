import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/foundation.dart';

typedef TransitModelClientBuilder =
    ModelClient Function({required String systemPrompt});

/// Owns the transit mode's non-widget state: its GenUI session, the saved
/// itinerary transit planner, and the map route overlay.
///
/// Extracted from the old transit page so the shell can keep the session (and
/// its conversation) alive across mode switches while swapping only the sheet
/// content widgets.
class TransitModeController {
  TransitModeController({
    required this._locationListenable,
    this.itineraryController,
    this.placeOverlayController,
    TransitModelClientBuilder? modelClientBuilder,
    SavedItineraryTransitPlanner? transitPlanner,
    DirectionsClient? directionsClient,
    LiveDeparturesClient? liveDeparturesClient,
    DateTime Function()? currentTime,
  }) : _transitPlanner =
           transitPlanner ??
           SavedItineraryTransitPlanner(client: GoogleRoutesTransitClient()),
       _ownsTransitPlanner = transitPlanner == null,
       _directionsClient = directionsClient ?? GoogleDirectionsClient(),
       _ownsDirectionsClient = directionsClient == null,
       _liveDeparturesClient = liveDeparturesClient ?? LiveDeparturesClient(),
       _ownsLiveDeparturesClient = liveDeparturesClient == null,
       _currentTime = currentTime ?? DateTime.now {
    session = GenUiSession(
      modelClientBuilder: modelClientBuilder ?? InceptionModelClient.new,
      contextProvider: _contextForModel,
      currentTime: currentTime,
    );
    journeyWatch = JourneyWatchController(
      client: _liveDeparturesClient,
      onReplan: sendMessage,
      now: _currentTime,
    );
  }

  final ValueListenable<LocationSnapshot> _locationListenable;
  final ItineraryController? itineraryController;
  final MapPlaceOverlayController? placeOverlayController;
  final SavedItineraryTransitPlanner _transitPlanner;
  final bool _ownsTransitPlanner;
  final DirectionsClient _directionsClient;
  final bool _ownsDirectionsClient;
  final LiveDeparturesClient _liveDeparturesClient;
  final bool _ownsLiveDeparturesClient;
  final DateTime Function() _currentTime;

  /// Decoded journey geometry, keyed by overlay id (small LRU).
  static const _geometryCacheLimit = 8;
  final _journeyGeometryCache = <String, MapRouteOverlay>{};
  final _geometryFetchesInFlight = <String>{};

  /// The transit GenUI session; lives as long as the controller.
  late final GenUiSession session;

  /// Polls the first ride leg of a user-selected generated journey.
  late final JourneyWatchController journeyWatch;

  /// The selected journey's polylines and markers, drawn on the map.
  final routeOverlay = ValueNotifier<MapRouteOverlay?>(null);

  /// True when a journey is selected but its geometry could not be resolved,
  /// so the sheet can say "route preview unavailable" instead of silently
  /// drawing nothing.
  final routePreviewUnavailable = ValueNotifier<bool>(false);

  /// The session state the sheet renders from.
  ValueListenable<GenUiSessionState> get state => session.conversationState;

  /// Sends a transit request, clearing map state from the previous answer.
  void sendMessage(String text) {
    final request = text.trim();
    if (request.isEmpty) return;

    routeOverlay.value = null;
    routePreviewUnavailable.value = false;
    placeOverlayController?.clearSearchResults();
    placeOverlayController?.clearModelAnnotations();
    unawaited(session.sendMessage(request));
  }

  /// Draws the tapped journey on the map, or flags that no preview exists.
  void handleJourneySelected(TransitJourney journey) =>
      handleRouteSelected(TransitRouteSelection(journey: journey));

  /// Draws the selected route on the map, or flags that no preview exists.
  ///
  /// A provisional overlay publishes immediately and doubles as the
  /// fallback: the synthesized stop-table path for transit journeys, or a
  /// straight origin→destination line when the selection carries exact
  /// coordinates (saved-itinerary hops, any geography). A Google Routes
  /// fetch then swaps in real street/track geometry when it succeeds.
  void handleRouteSelected(TransitRouteSelection selection) {
    final journey = selection.journey;
    final mode = selection.mode;
    final currentLocation = _locationListenable.value.fix?.coordinate;

    final origin =
        selection.origin ??
        transitRouteCoordinateFor(
          journey.from,
          lineId: journey.firstRide?.line,
          currentLocation: currentLocation,
        );
    final destination =
        selection.destination ??
        transitRouteCoordinateFor(
          journey.to,
          lineId: journey.lastRide?.line,
          currentLocation: currentLocation,
        );

    MapRouteOverlay? overlay;
    if (mode == TransitRouteMode.transit) {
      overlay = buildTransitJourneyRouteOverlay(
        journey,
        currentLocation: currentLocation,
      );
    }
    overlay ??= _provisionalOverlay(
      journey,
      mode: mode,
      origin: origin,
      destination: destination,
    );

    routeOverlay.value = overlay;
    routePreviewUnavailable.value = overlay == null;
    if (overlay == null) return;

    final cached = _journeyGeometryCache[overlay.id];
    if (cached != null) {
      routeOverlay.value = cached;
      return;
    }
    if (origin == null || destination == null) return;
    if (!_geometryFetchesInFlight.add(overlay.id)) return;
    unawaited(
      _upgradeRouteGeometry(
        provisional: overlay,
        mode: mode,
        origin: origin,
        destination: destination,
        fromLabel: journey.from,
        toLabel: journey.to,
      ),
    );
  }

  /// A straight origin→destination line in the mode's map style, published
  /// while real geometry loads — and kept if the fetch fails.
  MapRouteOverlay? _provisionalOverlay(
    TransitJourney journey, {
    required TransitRouteMode mode,
    required LocationCoordinate? origin,
    required LocationCoordinate? destination,
  }) {
    if (origin == null || destination == null) return null;

    final line = journey.firstRide?.resolvedLine ?? fallbackTransitLine;
    final segment = switch (mode) {
      TransitRouteMode.walk => MapRouteSegment(
        points: [origin, destination],
        color: BayHopRouteColors.walk,
        label: 'Walk',
        dashed: true,
      ),
      TransitRouteMode.drive => MapRouteSegment(
        points: [origin, destination],
        color: BayHopColors.aiBlue,
        label: 'Drive',
      ),
      TransitRouteMode.transit => MapRouteSegment(
        points: [origin, destination],
        color: line.color,
        label: line.label,
      ),
    };

    return MapRouteOverlay(
      id: _selectionOverlayId(journey, mode),
      segments: [segment],
      markers: [
        MapRouteMarker(
          coordinate: origin,
          label: journey.from,
          kind: MapRouteMarkerKind.origin,
          color: BayHopRouteColors.walk,
        ),
        MapRouteMarker(
          coordinate: destination,
          label: journey.to,
          kind: MapRouteMarkerKind.destination,
          color: BayHopColors.aiBlue,
        ),
      ],
    );
  }

  /// Walk/drive selections of the same hop must not share a cache entry (or
  /// camera signature) with each other or the transit journey.
  String _selectionOverlayId(TransitJourney journey, TransitRouteMode mode) {
    final base = transitJourneyOverlayId(journey);
    return mode == TransitRouteMode.transit ? base : '$base:${mode.name}';
  }

  Future<void> _upgradeRouteGeometry({
    required MapRouteOverlay provisional,
    required TransitRouteMode mode,
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required String fromLabel,
    required String toLabel,
  }) async {
    try {
      final route = await _directionsClient.fetchRoute(
        origin: origin,
        destination: destination,
        mode: switch (mode) {
          TransitRouteMode.transit => DirectionsTravelMode.transit,
          TransitRouteMode.walk => DirectionsTravelMode.walk,
          TransitRouteMode.drive => DirectionsTravelMode.drive,
        },
        departureTime: mode == TransitRouteMode.transit ? _currentTime() : null,
      );

      final upgraded = buildDirectionsRouteOverlay(
        route,
        origin: origin,
        originLabel: _markerLabel(
          provisional,
          MapRouteMarkerKind.origin,
          fromLabel,
        ),
        destination: DirectionsPlace(
          label: _markerLabel(
            provisional,
            MapRouteMarkerKind.destination,
            toLabel,
          ),
          coordinate: destination,
        ),
        // The provisional overlay's id, so the camera signature (and this
        // cache entry) stay stable across the geometry swap.
        overlayId: provisional.id,
      );
      if (upgraded.segments.isEmpty) return;

      _cacheJourneyGeometry(provisional.id, upgraded);
      // Publish only if this route is still the one on the map.
      if (routeOverlay.value?.id == provisional.id) {
        routeOverlay.value = upgraded;
      }
    } on Exception catch (error) {
      // The provisional overlay stays on screen — real geometry is only an
      // upgrade, never a requirement.
      debugPrint('Transit route geometry upgrade failed: $error');
    } finally {
      _geometryFetchesInFlight.remove(provisional.id);
    }
  }

  String _markerLabel(
    MapRouteOverlay overlay,
    MapRouteMarkerKind kind,
    String fallback,
  ) {
    for (final marker in overlay.markers) {
      if (marker.kind == kind && marker.label.isNotEmpty) return marker.label;
    }
    return fallback;
  }

  void _cacheJourneyGeometry(String id, MapRouteOverlay overlay) {
    _journeyGeometryCache
      ..remove(id)
      ..[id] = overlay;
    if (_journeyGeometryCache.length > _geometryCacheLimit) {
      _journeyGeometryCache.remove(_journeyGeometryCache.keys.first);
    }
  }

  /// Plans the saved itinerary with real transit data, then asks the model to
  /// render the planner-backed segments.
  Future<void> routeSavedItinerary({
    List<ItineraryStop>? stops,
    String? fallbackQuery,
  }) async {
    final effectiveStops =
        stops ?? itineraryController?.value ?? const <ItineraryStop>[];
    final query = fallbackQuery ?? transitRouteRequestFor(effectiveStops);
    if (query == null) return;

    final plan = await _transitPlanner.plan(
      stops: effectiveStops,
      currentLocation: _locationListenable.value.fix?.coordinate,
      departureTime: _currentTime(),
    );

    sendMessage(_routeRequestWithPlannerFacts(query, plan));
  }

  void dispose() {
    journeyWatch.dispose();
    session.dispose();
    routeOverlay.dispose();
    routePreviewUnavailable.dispose();
    if (_ownsTransitPlanner) _transitPlanner.close();
    if (_ownsDirectionsClient) _directionsClient.close();
    if (_ownsLiveDeparturesClient) _liveDeparturesClient.close();
  }

  String _contextForModel() {
    return [
      _locationContextForModel(),
      itineraryController?.toTransitPromptContext() ??
          'Saved itinerary: unavailable.',
    ].join(' ');
  }

  String _locationContextForModel() {
    return _locationListenable.value.promptContext ??
        'User location snapshot: unavailable (location has not been shared). '
            "Do not infer the user's current station.";
  }

  String _routeRequestWithPlannerFacts(
    String query,
    SavedItineraryTransitPlan plan,
  ) {
    final structuredFacts = _prettyJson(plan.toStructuredJson());
    final statusAndNotes = _plannerStatusAndNotes(plan);

    if (!plan.hasRenderableSegments) {
      return '$query\n'
          '$statusAndNotes\n'
          'Ordered saved-itinerary planner facts JSON:\n'
          '$structuredFacts\n'
          'Transit planner facts are unavailable for every segment. Render '
          'each unavailable segment as a TransitNote with tone "warning" '
          'only. Do not render a TransitItinerary, TransitJourney, or '
          'TransitDepartures card for this request. Never use 0-minute '
          'placeholder route times.';
    }

    return '$query\n'
        '$statusAndNotes\n'
        'Ordered saved-itinerary planner facts JSON (a ready-to-render '
        'TransitItinerary component):\n'
        '$structuredFacts\n'
        'Render exactly one TransitItinerary component and copy the supplied '
        'component JSON exactly: every segments entry in order, including '
        "alternatives and unavailable note segments, every segment's "
        'fromLat/fromLng/toLat/toLng coordinates and walk/drive option '
        "objects, and each nested journey's depart, arrive, duration, "
        'changes, fare when present, and ordered legs unchanged. Never '
        'invent, round, or drop coordinates or walk/drive options. Do not '
        'recompute arrive or duration from leg minutes, and do not render '
        'per-segment TransitJourney or TransitNote cards for these segments. '
        'Do not estimate, alter, or replace route times, and never use '
        '0-minute placeholder route times.';
  }
}

String _plannerStatusAndNotes(SavedItineraryTransitPlan plan) {
  final notes = plan.notes.isEmpty ? 'none' : plan.notes.join(' ');
  return 'Saved itinerary transit planner status: ${plan.status.name}. '
      'Planner notes: $notes.';
}

String _prettyJson(Map<String, Object?> value) {
  return const JsonEncoder.withIndent('  ').convert(value);
}
