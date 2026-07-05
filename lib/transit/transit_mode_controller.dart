import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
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
    DateTime Function()? currentTime,
  }) : _transitPlanner =
           transitPlanner ??
           SavedItineraryTransitPlanner(client: GoogleRoutesTransitClient()),
       _ownsTransitPlanner = transitPlanner == null,
       _currentTime = currentTime ?? DateTime.now {
    session = GenUiSession(
      modelClientBuilder: modelClientBuilder ?? InceptionModelClient.new,
      contextProvider: _contextForModel,
      currentTime: currentTime,
    );
  }

  final ValueListenable<LocationSnapshot> _locationListenable;
  final ItineraryController? itineraryController;
  final MapPlaceOverlayController? placeOverlayController;
  final SavedItineraryTransitPlanner _transitPlanner;
  final bool _ownsTransitPlanner;
  final DateTime Function() _currentTime;

  /// The transit GenUI session; lives as long as the controller.
  late final GenUiSession session;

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
    unawaited(session.sendMessage(request));
  }

  /// Draws the tapped journey on the map, or flags that no preview exists.
  void handleJourneySelected(TransitJourney journey) {
    final overlay = buildTransitJourneyRouteOverlay(
      journey,
      currentLocation: _locationListenable.value.fix?.coordinate,
    );
    routeOverlay.value = overlay;
    routePreviewUnavailable.value = overlay == null;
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
    session.dispose();
    routeOverlay.dispose();
    routePreviewUnavailable.dispose();
    if (_ownsTransitPlanner) _transitPlanner.close();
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

    if (!plan.hasAvailableSegments) {
      return '$query\n'
          '$statusAndNotes\n'
          'Ordered saved-itinerary planner facts JSON:\n'
          '$structuredFacts\n'
          'Transit planner facts are unavailable for every segment. Render '
          'each unavailable segment as a TransitNote with tone "warning" '
          'only. Do not render TransitJourney or TransitDepartures cards for '
          'this request. Never use 0-minute placeholder route times.';
    }

    return '$query\n'
        '$statusAndNotes\n'
        'Ordered saved-itinerary planner facts JSON:\n'
        '$structuredFacts\n'
        'Render available planner-backed segments in the JSON order as '
        'TransitJourney cards. Copy each TransitJourney field exactly, '
        'including depart, arrive, duration, changes, fare when present, and '
        'the ordered legs; do not recompute arrive or duration from leg '
        'minutes. Render unavailable segments as TransitNote cards with tone '
        '"warning" only, in their saved-itinerary position. Do not estimate, '
        'alter, or replace route times, and never use 0-minute placeholder '
        'route times.';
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
