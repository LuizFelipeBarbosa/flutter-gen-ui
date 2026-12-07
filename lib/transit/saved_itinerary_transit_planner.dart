import 'dart:math' as math;

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_plan.dart';
import 'package:bayhop/transit/transit_models.dart';

export 'package:bayhop/transit/saved_itinerary_transit_plan.dart';

const double _maxOriginMeters = 100 * 1000;
const int _maxWalkMinutes = 180;
const _noFab = 'Do not fabricate times for this segment.';
const _unavailableNote =
    'Transit planner facts are unavailable; do not fabricate route times.';
const _approxNote =
    'An earlier segment could not be timed, so later departures are earliest '
    'estimates based on the requested departure shown for each segment.';

class SavedItineraryTransitPlanner {
  SavedItineraryTransitPlanner({
    required this.client,
    DirectionsClient? directionsClient,
  }) : _directions = directionsClient ?? GoogleDirectionsClient(),
       _ownsDirections = directionsClient == null;

  final TransitRouteClient client;
  final DirectionsClient _directions;
  final bool _ownsDirections;

  void close() {
    client.close();
    if (_ownsDirections) _directions.close();
  }

  Future<SavedItineraryTransitPlan> plan({
    required List<ItineraryStop> stops,
    required DateTime departureTime,
    LocationCoordinate? currentLocation,
  }) async {
    if (stops.isEmpty) {
      return const SavedItineraryTransitPlan(
        SavedItineraryTransitPlanStatus.unavailable,
        [],
        ['Saved itinerary is empty; no transit route was planned.'],
      );
    }
    final notes = <String>[];
    final segments = <SavedItineraryTransitSegment>[];
    var nextDep = departureTime;
    var approx = false;
    var fromApprox = false;

    Future<void> addHop(
      String from,
      LocationCoordinate? o,
      ItineraryStop to, [
      int dwell = 0,
    ]) async {
      if (dwell > 0) nextDep = nextDep.add(Duration(minutes: dwell));
      final d = _coord(to);
      if (o != null && d != null && approx) fromApprox = true;
      final seg = await _planSegment(from, to.title, o, d, nextDep);
      segments.add(seg);
      final after = _nextDepAfter(seg, nextDep);
      after == null ? approx = true : nextDep = after;
    }

    if (currentLocation == null) {
      notes.add(
        'Current location is unavailable, so the first saved stop is the '
        'starting point.',
      );
    } else if (_coord(stops.first) case final dest?
        when distanceMetersBetween(currentLocation, dest) > _maxOriginMeters) {
      final d = formatDistanceMeters(
        distanceMetersBetween(currentLocation, dest),
      );
      notes.add(
        'Current location is $d from ${stops.first.title}, so the plan starts '
        'at the first saved stop.',
      );
    } else {
      await addHop('Current location', currentLocation, stops.first);
    }

    for (var i = 0; i < stops.length - 1; i++) {
      final a = stops[i];
      await addHop(a.title, _coord(a), stops[i + 1], a.durationMinutes);
    }

    final unavail = segments.isEmpty || segments.every((s) => !s.renderable);
    return SavedItineraryTransitPlan(
      unavail
          ? SavedItineraryTransitPlanStatus.unavailable
          : segments.every((s) => s.available)
          ? SavedItineraryTransitPlanStatus.available
          : SavedItineraryTransitPlanStatus.partial,
      segments,
      [...notes, if (fromApprox) _approxNote, if (unavail) _unavailableNote],
    );
  }

  Future<SavedItineraryTransitSegment> _planSegment(
    String from,
    String to,
    LocationCoordinate? o,
    LocationCoordinate? d,
    DateTime dep,
  ) async {
    SavedItineraryTransitSegment seg([
      String? note,
      GoogleRoutesTransitJourney? journey,
      SavedItineraryModeOption? walk,
      SavedItineraryModeOption? drive,
    ]) => SavedItineraryTransitSegment(
      from,
      to,
      dep,
      o,
      d,
      journey: journey,
      walkOption: walk,
      driveOption: drive,
      note: note,
    );

    if (o == null || d == null) {
      final miss = [if (o == null) from, if (d == null) to].join(' and ');
      return seg(
        'Missing coordinates for $miss; no data-backed transit time is '
        'available.',
      );
    }

    Future<SavedItineraryTransitSegment> alternatives(String note) async {
      final [rawWalk, drive] = await Future.wait(
        [DirectionsTravelMode.walk, DirectionsTravelMode.drive].map((m) async {
          try {
            final r = await _directions.fetchRoute(
              origin: o,
              destination: d,
              mode: m,
            );
            final mins = r.durationMinutes;
            return (
              minutes: mins,
              distanceMeters: r.distanceMeters,
              departClock: _clockOf(dep),
              arriveClock: _clockOf(dep.add(Duration(minutes: mins))),
            );
          } on Object {
            return null;
          }
        }),
      );
      final walk = (rawWalk?.minutes ?? 0) > _maxWalkMinutes ? null : rawWalk;
      return walk == null && drive == null
          ? seg(note)
          : seg(
              'No transit route was found for this hop; the walk and drive '
              'times are data-backed.',
              null,
              walk,
              drive,
            );
    }

    try {
      final j = await client.fetchBestRoute(
        origin: o,
        destination: d,
        departureTime: dep,
        originName: from,
        destinationName: to,
      );
      final usable =
          j.durationMinutes > 0 &&
          j.departClock != '--:--' &&
          j.arriveClock != '--:--' &&
          j.legs.any((l) => l.durationMinutes > 0);
      return usable
          ? seg(null, j)
          : alternatives(
              'Google Routes returned no usable transit times for this '
              'segment. $_noFab',
            );
    } on GoogleRoutesTransitException catch (e) {
      final note = '${e.message}. $_noFab';
      return RegExp('api[_ ]key', caseSensitive: false).hasMatch(e.message)
          ? seg(note)
          : alternatives(note);
    } on Object catch (e) {
      return seg('Transit planner request failed unexpectedly: $e. $_noFab');
    }
  }
}

LocationCoordinate? _coord(ItineraryStop s) =>
    s.latitude != null && s.longitude != null
    ? LocationCoordinate(latitude: s.latitude!, longitude: s.longitude!)
    : null;

DateTime? _nextDepAfter(SavedItineraryTransitSegment s, DateTime fb) {
  if (s.journey?.arrivalDateTime case final a?) return a;
  final mins = [
    ?s.journey?.durationMinutes,
    ?s.walkOption?.minutes,
    ?s.driveOption?.minutes,
  ];
  return mins.isEmpty ? null : fb.add(Duration(minutes: mins.reduce(math.min)));
}

String _clockOf(DateTime v) {
  final l = v.isUtc ? v.toLocal() : v;
  return formatClockMinutes(l.hour * 60 + l.minute);
}
