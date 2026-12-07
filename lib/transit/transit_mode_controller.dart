import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_route_overlay.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/genui_tools.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/places/places.dart';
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
const _noItinerary = 'Saved itinerary: unavailable.';
const _noLocation =
    'User location snapshot: unavailable (location has not been shared). '
    "Do not infer the user's current station.";

class TransitModeController {
  TransitModeController({
    required this._locationListenable,
    this.itineraryController,
    this.placeOverlayController,
    TransitModelClientBuilder? modelClientBuilder,
    SavedItineraryTransitPlanner? transitPlanner,
    DirectionsClient? directionsClient,
    LiveDeparturesClient? liveDeparturesClient,
    GooglePlacesClient? placesClient,
    TransitRouteClient? routeClient,
    DateTime Function()? currentTime,
  }) : _directions = directionsClient ?? GoogleDirectionsClient(),
       _now = currentTime ?? DateTime.now {
    final ownedRouteClient = routeClient == null && transitPlanner == null
        ? GoogleRoutesTransitClient()
        : null;
    final activeRouteClient = routeClient ?? ownedRouteClient;
    _planner =
        transitPlanner ??
        SavedItineraryTransitPlanner(
          client: activeRouteClient ?? GoogleRoutesTransitClient(),
          directionsClient: _directions,
        );
    final live = liveDeparturesClient ?? LiveDeparturesClient();
    if (transitPlanner == null) _closers.add(_planner.close);
    if (directionsClient == null) _closers.add(_directions.close);
    if (liveDeparturesClient == null) _closers.add(live.close);
    session = GenUiSession(
      modelClientBuilder: modelClientBuilder ?? InceptionModelClient.new,
      tools: buildBayHopGenUiTools(
        placesClient: placesClient,
        routeClient: activeRouteClient,
        directionsClient: _directions,
        liveDeparturesClient: live,
        now: currentTime,
      ),
      contextProvider: () =>
          '${_locationListenable.value.promptContext ?? _noLocation} '
          '${itineraryController?.toTransitPromptContext() ?? _noItinerary}',
      currentTime: currentTime,
    );
    journeyWatch = JourneyWatchController(
      client: live,
      onReplan: sendMessage,
      now: _now,
    );
  }

  final ValueListenable<LocationSnapshot> _locationListenable;
  final ItineraryController? itineraryController;
  final MapPlaceOverlayController? placeOverlayController;
  late final SavedItineraryTransitPlanner _planner;
  final DirectionsClient _directions;
  final DateTime Function() _now;
  final _closers = <VoidCallback>[];
  final _cache = <String, MapRouteOverlay>{};
  final _inFlight = <String>{};
  var _disposed = false;
  var _requestSeq = 0;
  late final GenUiSession session;
  late final JourneyWatchController journeyWatch;
  final routeOverlay = ValueNotifier<MapRouteOverlay?>(null);
  final routePreviewUnavailable = ValueNotifier<bool>(false);
  final isPlanning = ValueNotifier<bool>(false);
  ValueListenable<GenUiSessionState> get state => session.conversationState;

  void clearRouteOverlay() {
    if (_disposed) return;
    routeOverlay.value = null;
    routePreviewUnavailable.value = true;
  }

  void sendMessage(String text) {
    final q = text.trim();
    if (_disposed || q.isEmpty) return;
    _requestSeq++;
    routeOverlay.value = null;
    routePreviewUnavailable.value = false;
    placeOverlayController?.clearSearchResults();
    placeOverlayController?.clearModelAnnotations();
    unawaited(session.sendMessage(q));
  }

  void handleJourneySelected(TransitJourney journey) =>
      handleRouteSelected(TransitRouteSelection(journey: journey));

  void handleRouteSelected(TransitRouteSelection sel) {
    if (_disposed) return;
    final j = sel.journey;
    final m = sel.mode;
    final cur = _locationListenable.value.fix?.coordinate;
    LocationCoordinate? pt(LocationCoordinate? p, String s, String? l) =>
        p ?? transitRouteCoordinateFor(s, lineId: l, currentLocation: cur);
    final o = pt(sel.origin, j.from, j.firstRide?.line);
    final d = pt(sel.destination, j.to, j.lastRide?.line);
    final id = transitJourneyOverlayId(j);
    final isTransit = m == TransitRouteMode.transit;
    final ov =
        (isTransit
            ? buildTransitJourneyRouteOverlay(j, currentLocation: cur)
            : null) ??
        (o == null || d == null
            ? null
            : buildDirectionsRouteOverlay(
                DirectionsRoute(
                  mode: DirectionsTravelMode.values.byName(m.name),
                  durationMinutes: j.duration,
                  distanceMeters: 0,
                  overviewPoints: [o, d],
                ),
                origin: o,
                originLabel: j.from,
                destination: DirectionsPlace(label: j.to, coordinate: d),
                overlayId: isTransit ? id : '$id:${m.name}',
              ));
    final cached = ov == null ? null : _cache[ov.id];
    routeOverlay.value = cached ?? ov;
    routePreviewUnavailable.value = ov == null;
    final canUpgrade = ov != null && cached == null && o != null && d != null;
    if (canUpgrade && _inFlight.add(ov.id)) {
      unawaited(_upgradeGeometry(ov, sel, o, d));
    }
  }

  Future<void> _upgradeGeometry(
    MapRouteOverlay ov,
    TransitRouteSelection sel,
    LocationCoordinate o,
    LocationCoordinate d,
  ) async {
    var oLbl = sel.journey.from;
    var dLbl = sel.journey.to;
    for (final m in ov.markers) {
      if (m.label.isEmpty) continue;
      if (m.kind == MapRouteMarkerKind.origin) oLbl = m.label;
      if (m.kind == MapRouteMarkerKind.destination) dLbl = m.label;
    }
    try {
      final route = await _directions.fetchRoute(
        origin: o,
        destination: d,
        mode: DirectionsTravelMode.values.byName(sel.mode.name),
        departureTime: sel.mode == TransitRouteMode.transit
            ? _departureTimeFor(sel.journey.depart)
            : null,
      );
      if (_disposed) return;
      if (sel.mode == TransitRouteMode.transit &&
          !_matchesSelectedTransit(sel.journey, route, ov)) {
        return;
      }
      final up = buildDirectionsRouteOverlay(
        route,
        origin: o,
        originLabel: oLbl,
        destination: DirectionsPlace(label: dLbl, coordinate: d),
        overlayId: ov.id,
      );
      if (up.segments.isEmpty) return;
      _cache.remove(ov.id);
      _cache[ov.id] = up;
      if (_cache.length > 8) _cache.remove(_cache.keys.first);
      if (routeOverlay.value?.id == ov.id) routeOverlay.value = up;
    } on Object catch (error) {
      debugPrint('Transit route geometry upgrade failed: $error');
    } finally {
      _inFlight.remove(ov.id);
    }
  }

  bool _matchesSelectedTransit(
    TransitJourney journey,
    DirectionsRoute route,
    MapRouteOverlay fallback,
  ) {
    final hasDetailed = fallback.segments.any(
      (s) => !s.dashed && s.points.length > 2,
    );
    if (!hasDetailed) return true;
    final wanted = {
      for (final l in journey.legs)
        if (l.type == TransitLegType.ride &&
            l.line.isNotEmpty &&
            !regionalLineIds.contains(l.line))
          l.line,
    };
    if (wanted.isEmpty) return true;
    final got = {
      for (final s in route.transitSteps)
        if (s.transitLineId.isNotEmpty) s.transitLineId,
    };
    return got.isEmpty || wanted.any(got.contains);
  }

  DateTime _departureTimeFor(String depart) {
    final now = _now();
    final mins = tryParseClockMinutes(depart);
    if (mins == null) return now;
    var dt = now.isUtc
        ? DateTime.utc(now.year, now.month, now.day, mins ~/ 60, mins % 60)
        : DateTime(now.year, now.month, now.day, mins ~/ 60, mins % 60);
    if (dt.isBefore(now.subtract(const Duration(minutes: 20)))) {
      dt = dt.add(const Duration(days: 1));
    }
    return dt;
  }

  Future<void> routeSavedItinerary({
    List<ItineraryStop>? stops,
    String? fallbackQuery,
  }) async {
    final list = stops ?? itineraryController?.value ?? const [];
    final q = fallbackQuery ?? transitRouteRequestFor(list);
    if (_disposed || q == null) return;
    final seq = ++_requestSeq;
    isPlanning.value = true;
    try {
      final p = await _planner.plan(
        stops: list,
        currentLocation: _locationListenable.value.fix?.coordinate,
        departureTime: _now(),
      );
      if (!_disposed && seq == _requestSeq) sendMessage(_routePrompt(q, p));
    } finally {
      if (!_disposed && seq == _requestSeq) isPlanning.value = false;
    }
  }

  void dispose() {
    _disposed = true;
    journeyWatch.dispose();
    session.dispose();
    routeOverlay.dispose();
    routePreviewUnavailable.dispose();
    isPlanning.dispose();
    for (final close in _closers) {
      close();
    }
  }

  String _routePrompt(String q, SavedItineraryTransitPlan p) {
    final j = const JsonEncoder.withIndent('  ').convert(p.toStructuredJson());
    final head =
        '$q\nSaved itinerary transit planner status: ${p.status.name}. '
        'Planner notes: ${p.notes.isEmpty ? 'none' : p.notes.join(' ')}.\n'
        'Ordered saved-itinerary planner facts JSON';
    return p.hasRenderableSegments
        ? '$head (TransitItinerary):\n$j\nRender exactly one TransitItinerary '
              'and copy the supplied component JSON exactly; never recompute '
              'arrive/duration or use 0-minute placeholders.'
        : '$head:\n$j\nRender unavailable segments as TransitNote '
              '(tone "warning") only; never use 0-minute placeholders.';
  }
}
