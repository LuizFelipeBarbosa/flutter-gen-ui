import 'package:bayhop/explore/itinerary.dart';

/// Builds the transit-planner request text for routing the saved itinerary.
///
/// Returns null when there is nothing to route.
String? transitRouteRequestFor(List<ItineraryStop> stops) {
  if (stops.isEmpty) return null;

  final rows = <String>[];
  for (var i = 0; i < stops.length; i++) {
    rows.add(stops[i].toTransitPromptRow(i + 1));
  }

  final routeScope = stops.length == 1
      ? 'Route me to this saved itinerary stop'
      : 'Route this saved itinerary in order';

  return '$routeScope: ${rows.join('; ')}. Generate one recommended '
      'TransitJourney first, keep the stop order, and include points of '
      'interest around the saved stops or route corridor as Google-backed '
      'cards/lists and eligible Google Maps POI markers.';
}
