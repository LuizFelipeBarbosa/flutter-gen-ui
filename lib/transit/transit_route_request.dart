import 'package:bayhop/explore/itinerary.dart';

/// Builds the transit-planner request text for routing the saved itinerary.
String? transitRouteRequestFor(List<ItineraryStop> stops) {
  if (stops.isEmpty) return null;
  final rows = [
    for (var i = 0; i < stops.length; i++) stops[i].toTransitPromptRow(i + 1),
  ].join('; ');
  final scope = stops.length == 1
      ? 'Route me to this saved itinerary stop'
      : 'Route this saved itinerary in order';
  return '$scope: $rows. Generate one recommended TransitJourney first, keep '
      'the stop order, and include points of interest around the saved stops '
      'or route corridor as Google-backed cards/lists and eligible Google Maps '
      'POI markers.';
}
