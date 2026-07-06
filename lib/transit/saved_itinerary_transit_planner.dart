import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_plan.dart';

export 'package:bayhop/transit/saved_itinerary_transit_plan.dart';

/// Beyond this distance the user's current location is not a useful transit
/// origin (they are planning a remote city), so the plan starts at the first
/// saved stop instead of forcing an impossible cross-region leg.
const double _maxCurrentLocationOriginMeters = 100 * 1000;

/// Walks longer than this are not a serious option for an itinerary hop, so
/// the fallback offers only the drive.
const int _maxWalkOptionMinutes = 180;

class SavedItineraryTransitPlanner {
  SavedItineraryTransitPlanner({
    required this.client,
    DirectionsClient? directionsClient,
  }) : _directionsClient = directionsClient ?? GoogleDirectionsClient(),
       _ownsDirectionsClient = directionsClient == null;

  final TransitRouteClient client;
  final DirectionsClient _directionsClient;
  final bool _ownsDirectionsClient;

  void close() {
    client.close();
    if (_ownsDirectionsClient) _directionsClient.close();
  }

  Future<SavedItineraryTransitPlan> plan({
    required List<ItineraryStop> stops,
    required DateTime departureTime,
    LocationCoordinate? currentLocation,
  }) async {
    if (stops.isEmpty) {
      return const SavedItineraryTransitPlan(
        status: SavedItineraryTransitPlanStatus.unavailable,
        segments: [],
        notes: ['Saved itinerary is empty; no transit route was planned.'],
      );
    }

    final segments = <SavedItineraryTransitSegment>[];
    final notes = <String>[];
    final baseline = _PlanBaseline(departureTime);

    await _planCurrentLocationLeg(
      currentLocation: currentLocation,
      firstStop: stops.first,
      segments: segments,
      notes: notes,
      baseline: baseline,
    );
    await _planStopChain(stops: stops, segments: segments, baseline: baseline);

    if (baseline.plannedFromApproximate) {
      notes.add(
        'An earlier segment could not be timed, so later departures are '
        'earliest estimates based on the requested departure shown for each '
        'segment.',
      );
    }

    if (segments.isEmpty || segments.every((segment) => !segment.renderable)) {
      return SavedItineraryTransitPlan(
        status: SavedItineraryTransitPlanStatus.unavailable,
        segments: segments,
        notes: [
          ...notes,
          _plannerUnavailableNote,
        ],
      );
    }

    return SavedItineraryTransitPlan(
      status: segments.every((segment) => segment.available)
          ? SavedItineraryTransitPlanStatus.available
          : SavedItineraryTransitPlanStatus.partial,
      segments: segments,
      notes: notes,
    );
  }

  /// Plans the current-location -> first-stop leg, or records why the plan
  /// starts at the first saved stop instead.
  Future<void> _planCurrentLocationLeg({
    required LocationCoordinate? currentLocation,
    required ItineraryStop firstStop,
    required List<SavedItineraryTransitSegment> segments,
    required List<String> notes,
    required _PlanBaseline baseline,
  }) async {
    if (currentLocation == null) {
      notes.add(
        'Current location is unavailable, so the first saved stop is the '
        'starting point.',
      );
      return;
    }

    final destination = _coordinateFor(firstStop);
    if (destination == null) {
      segments.add(
        SavedItineraryTransitSegment.unavailable(
          fromName: 'Current location',
          toName: firstStop.title,
          requestedDepartureTime: baseline.nextDeparture,
          origin: currentLocation,
          note:
              'Missing coordinates for ${firstStop.title}; no '
              'data-backed transit time is available.',
        ),
      );
      baseline.approximate = true;
    } else if (distanceMetersBetween(currentLocation, destination) >
        _maxCurrentLocationOriginMeters) {
      final distanceLabel = formatDistanceMeters(
        distanceMetersBetween(currentLocation, destination),
      );
      notes.add(
        'Current location is $distanceLabel from ${firstStop.title}, so '
        'the plan starts at the first saved stop.',
      );
    } else {
      final segment = await _planSegment(
        fromName: 'Current location',
        toName: firstStop.title,
        origin: currentLocation,
        destination: destination,
        departureTime: baseline.nextDeparture,
      );
      segments.add(segment);
      baseline.advanceAfter(segment);
    }
  }

  /// Plans each saved stop-to-stop hop, advancing the departure baseline by
  /// the visit duration at each origin stop.
  Future<void> _planStopChain({
    required List<ItineraryStop> stops,
    required List<SavedItineraryTransitSegment> segments,
    required _PlanBaseline baseline,
  }) async {
    for (var index = 0; index < stops.length - 1; index++) {
      final fromStop = stops[index];
      final toStop = stops[index + 1];
      baseline.nextDeparture = baseline.nextDeparture.add(
        Duration(minutes: fromStop.durationMinutes),
      );

      final origin = _coordinateFor(fromStop);
      final destination = _coordinateFor(toStop);
      if (origin == null || destination == null) {
        segments.add(
          SavedItineraryTransitSegment.unavailable(
            fromName: fromStop.title,
            toName: toStop.title,
            requestedDepartureTime: baseline.nextDeparture,
            origin: origin,
            destination: destination,
            note: _missingCoordinateNote(fromStop, toStop),
          ),
        );
        baseline.approximate = true;
        continue;
      }

      if (baseline.approximate) baseline.plannedFromApproximate = true;
      final segment = await _planSegment(
        fromName: fromStop.title,
        toName: toStop.title,
        origin: origin,
        destination: destination,
        departureTime: baseline.nextDeparture,
      );
      segments.add(segment);
      baseline.advanceAfter(segment);
    }
  }

  Future<SavedItineraryTransitSegment> _planSegment({
    required String fromName,
    required String toName,
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DateTime departureTime,
  }) async {
    try {
      final journey = await client.fetchBestRoute(
        origin: origin,
        destination: destination,
        departureTime: departureTime,
        originName: fromName,
        destinationName: toName,
      );
      if (!_hasUsableTiming(journey)) {
        return _planAlternatives(
          fromName: fromName,
          toName: toName,
          origin: origin,
          destination: destination,
          departureTime: departureTime,
          transitNote:
              'Google Routes returned no usable transit times for this '
              'segment. Do not fabricate times for this segment.',
        );
      }
      return SavedItineraryTransitSegment.available(
        fromName: fromName,
        toName: toName,
        requestedDepartureTime: departureTime,
        origin: origin,
        destination: destination,
        journey: journey,
      );
    } on GoogleRoutesTransitException catch (error) {
      return _planAlternatives(
        fromName: fromName,
        toName: toName,
        origin: origin,
        destination: destination,
        departureTime: departureTime,
        transitNote:
            '${error.message}. Do not fabricate times for this '
            'segment.',
      );
    } on Object catch (error) {
      return SavedItineraryTransitSegment.unavailable(
        fromName: fromName,
        toName: toName,
        requestedDepartureTime: departureTime,
        origin: origin,
        destination: destination,
        note:
            'Transit planner request failed unexpectedly: $error. '
            'Do not fabricate times for this segment.',
      );
    }
  }

  /// No usable transit for this hop: offer data-backed walk and drive times
  /// instead, or fall through to the unavailable note when neither routes.
  Future<SavedItineraryTransitSegment> _planAlternatives({
    required String fromName,
    required String toName,
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DateTime departureTime,
    required String transitNote,
  }) async {
    final options = await Future.wait([
      _fetchModeOption(
        DirectionsTravelMode.walk,
        origin: origin,
        destination: destination,
        departureTime: departureTime,
      ),
      _fetchModeOption(
        DirectionsTravelMode.drive,
        origin: origin,
        destination: destination,
        departureTime: departureTime,
      ),
    ]);

    var walkOption = options[0];
    final driveOption = options[1];
    if (walkOption != null && walkOption.minutes > _maxWalkOptionMinutes) {
      walkOption = null;
    }

    if (walkOption == null && driveOption == null) {
      return SavedItineraryTransitSegment.unavailable(
        fromName: fromName,
        toName: toName,
        requestedDepartureTime: departureTime,
        origin: origin,
        destination: destination,
        note: transitNote,
      );
    }

    return SavedItineraryTransitSegment.alternatives(
      fromName: fromName,
      toName: toName,
      requestedDepartureTime: departureTime,
      origin: origin,
      destination: destination,
      walkOption: walkOption,
      driveOption: driveOption,
      note:
          'No transit route was found for this hop; the walk and drive '
          'times are data-backed.',
    );
  }

  Future<SavedItineraryModeOption?> _fetchModeOption(
    DirectionsTravelMode mode, {
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DateTime departureTime,
  }) async {
    try {
      final route = await _directionsClient.fetchRoute(
        origin: origin,
        destination: destination,
        mode: mode,
      );
      return SavedItineraryModeOption(
        minutes: route.durationMinutes,
        distanceMeters: route.distanceMeters,
        departClock: _clockOf(departureTime),
        arriveClock: _clockOf(
          departureTime.add(Duration(minutes: route.durationMinutes)),
        ),
      );
    } on Exception {
      return null;
    }
  }
}

/// The running departure baseline. When a segment cannot be timed the
/// baseline simply stops advancing instead of starving later segments:
/// they are still routed with real Google data for their requested
/// departure, and a note flags the linkage as an earliest estimate.
class _PlanBaseline {
  _PlanBaseline(this.nextDeparture);

  DateTime nextDeparture;
  bool approximate = false;
  bool plannedFromApproximate = false;

  /// Advances past [segment]'s travel time, or marks the baseline
  /// approximate when the segment carries no usable timing.
  void advanceAfter(SavedItineraryTransitSegment segment) {
    final departureAfter = _nextDepartureAfterTravel(segment, nextDeparture);
    if (departureAfter == null) {
      approximate = true;
    } else {
      nextDeparture = departureAfter;
    }
  }
}

bool _hasUsableTiming(GoogleRoutesTransitJourney journey) {
  if (journey.durationMinutes <= 0) return false;
  if (journey.departClock == '--:--' || journey.arriveClock == '--:--') {
    return false;
  }
  return journey.legs.any((leg) => leg.durationMinutes > 0);
}

LocationCoordinate? _coordinateFor(ItineraryStop stop) {
  final latitude = stop.latitude;
  final longitude = stop.longitude;
  if (latitude == null || longitude == null) return null;
  return LocationCoordinate(latitude: latitude, longitude: longitude);
}

String _missingCoordinateNote(ItineraryStop fromStop, ItineraryStop toStop) {
  final missing = [
    if (fromStop.latitude == null || fromStop.longitude == null) fromStop.title,
    if (toStop.latitude == null || toStop.longitude == null) toStop.title,
  ];
  return 'Missing coordinates for ${missing.join(' and ')}; no data-backed '
      'transit time is available.';
}

DateTime? _nextDepartureAfterTravel(
  SavedItineraryTransitSegment segment,
  DateTime fallbackDeparture,
) {
  final arrival = segment.journey?.arrivalDateTime;
  if (arrival != null) return arrival;
  final duration = segment.journey?.durationMinutes;
  if (duration != null) {
    return fallbackDeparture.add(Duration(minutes: duration));
  }
  // A walk/drive hop advances the baseline by its faster option — an
  // earliest estimate, consistent with the requested-departure semantics.
  final optionMinutes = [
    if (segment.walkOption case final walk?) walk.minutes,
    if (segment.driveOption case final drive?) drive.minutes,
  ];
  if (optionMinutes.isNotEmpty) {
    return fallbackDeparture.add(
      Duration(minutes: optionMinutes.reduce((a, b) => a < b ? a : b)),
    );
  }
  return null;
}

String _clockOf(DateTime value) {
  final local = value.isUtc ? value.toLocal() : value;
  return '${local.hour}:${local.minute.toString().padLeft(2, '0')}';
}

const _plannerUnavailableNote =
    'Transit planner facts are unavailable; do not fabricate route times.';
