import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';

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
    // The running departure baseline. When a segment cannot be timed the
    // baseline simply stops advancing instead of starving later segments:
    // they are still routed with real Google data for their requested
    // departure, and a note flags the linkage as an earliest estimate.
    var nextDeparture = departureTime;
    var baselineApproximate = false;
    var plannedFromApproximateBaseline = false;

    if (currentLocation == null) {
      notes.add(
        'Current location is unavailable, so the first saved stop is the '
        'starting point.',
      );
    } else {
      final firstStop = stops.first;
      final destination = _coordinateFor(firstStop);
      if (destination == null) {
        segments.add(
          SavedItineraryTransitSegment.unavailable(
            fromName: 'Current location',
            toName: firstStop.title,
            requestedDepartureTime: nextDeparture,
            origin: currentLocation,
            note:
                'Missing coordinates for ${firstStop.title}; no '
                'data-backed transit time is available.',
          ),
        );
        baselineApproximate = true;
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
          departureTime: nextDeparture,
        );
        segments.add(segment);
        final departureAfter = _nextDepartureAfterTravel(
          segment,
          nextDeparture,
        );
        if (departureAfter == null) {
          baselineApproximate = true;
        } else {
          nextDeparture = departureAfter;
        }
      }
    }

    for (var index = 0; index < stops.length - 1; index++) {
      final fromStop = stops[index];
      final toStop = stops[index + 1];
      nextDeparture = nextDeparture.add(
        Duration(minutes: fromStop.durationMinutes),
      );

      final origin = _coordinateFor(fromStop);
      final destination = _coordinateFor(toStop);
      if (origin == null || destination == null) {
        segments.add(
          SavedItineraryTransitSegment.unavailable(
            fromName: fromStop.title,
            toName: toStop.title,
            requestedDepartureTime: nextDeparture,
            origin: origin,
            destination: destination,
            note: _missingCoordinateNote(fromStop, toStop),
          ),
        );
        baselineApproximate = true;
        continue;
      }

      if (baselineApproximate) plannedFromApproximateBaseline = true;
      final segment = await _planSegment(
        fromName: fromStop.title,
        toName: toStop.title,
        origin: origin,
        destination: destination,
        departureTime: nextDeparture,
      );
      segments.add(segment);
      final departureAfter = _nextDepartureAfterTravel(segment, nextDeparture);
      if (departureAfter == null) {
        baselineApproximate = true;
      } else {
        nextDeparture = departureAfter;
      }
    }

    if (plannedFromApproximateBaseline) {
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

bool _hasUsableTiming(GoogleRoutesTransitJourney journey) {
  if (journey.durationMinutes <= 0) return false;
  if (journey.departClock == '--:--' || journey.arriveClock == '--:--') {
    return false;
  }
  return journey.legs.any((leg) => leg.durationMinutes > 0);
}

enum SavedItineraryTransitPlanStatus { available, partial, unavailable }

class SavedItineraryTransitPlan {
  const SavedItineraryTransitPlan({
    required this.status,
    required this.segments,
    this.notes = const [],
  });

  final SavedItineraryTransitPlanStatus status;
  final List<SavedItineraryTransitSegment> segments;
  final List<String> notes;

  bool get available => status == SavedItineraryTransitPlanStatus.available;
  bool get hasAvailableSegments {
    return segments.any((segment) => segment.available);
  }

  /// Whether any hop gives the user a route to select — a transit journey or
  /// walk/drive options. Gates whether a TransitItinerary is rendered at all.
  bool get hasRenderableSegments {
    return segments.any((segment) => segment.renderable);
  }

  /// The ready-to-render TransitItinerary component payload: the model is
  /// instructed to copy this JSON verbatim as one component, so every
  /// stop-to-stop hop becomes one page of the itinerary pager card.
  Map<String, Object?> toStructuredJson() {
    return {
      'component': 'TransitItinerary',
      'segments': _structuredSegments(),
    };
  }

  String toPromptContext() {
    final buffer = StringBuffer(
      'Saved itinerary transit planner status: ${status.name}. ',
    );
    if (notes.isNotEmpty) buffer.write('Notes: ${notes.join(' ')} ');
    if (segments.isEmpty) return buffer.toString().trim();

    buffer.write('Segments: ');
    for (var index = 0; index < segments.length; index++) {
      if (index > 0) buffer.write(' ');
      buffer.write('${index + 1}. ${segments[index].toPromptFacts()}');
    }
    return buffer.toString().trim();
  }

  List<Map<String, Object?>> _structuredSegments() {
    final firstAvailableIndex = segments.indexWhere(
      (segment) => segment.available,
    );

    return [
      for (var index = 0; index < segments.length; index++)
        segments[index].toStructuredJson(
          index: index + 1,
          recommended: index == firstAvailableIndex,
        ),
    ];
  }
}

/// A data-backed walk or drive time for a hop with no usable transit route.
/// Clocks are computed from the hop's requested departure — the Routes API
/// does not accept a departure time for WALK or DRIVE.
class SavedItineraryModeOption {
  const SavedItineraryModeOption({
    required this.minutes,
    required this.distanceMeters,
    required this.departClock,
    required this.arriveClock,
  });

  final int minutes;
  final int distanceMeters;
  final String departClock;
  final String arriveClock;

  Map<String, Object?> toJson() {
    return {
      'mins': minutes,
      if (distanceMeters > 0) 'distanceMeters': distanceMeters,
      'depart': departClock,
      'arrive': arriveClock,
    };
  }

  String toPromptFacts(String modeLabel) {
    return '$modeLabel $minutes min (depart $departClock, '
        'arrive $arriveClock)';
  }
}

class SavedItineraryTransitSegment {
  const SavedItineraryTransitSegment.available({
    required this.fromName,
    required this.toName,
    required this.journey,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : note = null,
       walkOption = null,
       driveOption = null;

  const SavedItineraryTransitSegment.unavailable({
    required this.fromName,
    required this.toName,
    required this.note,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : journey = null,
       walkOption = null,
       driveOption = null;

  const SavedItineraryTransitSegment.alternatives({
    required this.fromName,
    required this.toName,
    required this.note,
    this.walkOption,
    this.driveOption,
    this.requestedDepartureTime,
    this.origin,
    this.destination,
  }) : journey = null;

  final String fromName;
  final String toName;
  final DateTime? requestedDepartureTime;
  final GoogleRoutesTransitJourney? journey;
  final SavedItineraryModeOption? walkOption;
  final SavedItineraryModeOption? driveOption;
  final LocationCoordinate? origin;
  final LocationCoordinate? destination;
  final String? note;

  bool get available => journey != null;
  bool get hasModeOptions => walkOption != null || driveOption != null;

  /// Whether this hop gives the user a route to select — a transit journey
  /// or at least one walk/drive option.
  bool get renderable => available || hasModeOptions;

  Map<String, Object?> toStructuredJson({
    required int index,
    required bool recommended,
  }) {
    final segment = {
      'index': index,
      'status': available
          ? 'available'
          : hasModeOptions
          ? 'alternatives'
          : 'unavailable',
      'from': fromName,
      'to': toName,
      'fromLat': _roundCoordinate(origin?.latitude),
      'fromLng': _roundCoordinate(origin?.longitude),
      'toLat': _roundCoordinate(destination?.latitude),
      'toLng': _roundCoordinate(destination?.longitude),
      'requestedDeparture': requestedDepartureTime == null
          ? null
          : _formatDateTime(requestedDepartureTime!),
    };

    final journey = this.journey;
    if (journey == null) {
      return {
        ...segment,
        'walk': walkOption?.toJson(),
        'drive': driveOption?.toJson(),
        'note': note,
      }..removeWhere((_, value) => value == null || value == '');
    }

    return {
      ...segment,
      'journey': journey.toTransitJourneyJson(
        recommended: recommended,
        tag: '',
      ),
    }..removeWhere((_, value) => value == null || value == '');
  }

  String toPromptFacts() {
    final routeLabel = '$fromName to $toName';
    final plannedAt = requestedDepartureTime == null
        ? ''
        : ' requested departure ${_formatDateTime(requestedDepartureTime!)}.';
    final journey = this.journey;
    if (journey == null) {
      if (hasModeOptions) {
        final options = [
          if (walkOption case final walk?) walk.toPromptFacts('walk'),
          if (driveOption case final drive?) drive.toPromptFacts('drive'),
        ].join(' or ');
        return '$routeLabel has no transit route; data-backed options: '
                '$options.$plannedAt'
            .trim();
      }
      return '$routeLabel unavailable.$plannedAt ${note ?? ''}'.trim();
    }

    return '${journey.toPromptFacts(label: routeLabel)}$plannedAt';
  }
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

/// 5 decimals ≈ 1 m — plenty for route endpoints, and keeps the
/// LLM-copied JSON compact.
double? _roundCoordinate(double? value) {
  if (value == null) return null;
  return double.parse(value.toStringAsFixed(5));
}

String _formatDateTime(DateTime value) {
  final local = value.isUtc ? value.toLocal() : value;
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')} $hour:$minute';
}

const _plannerUnavailableNote =
    'Transit planner facts are unavailable; do not fabricate route times.';
