import 'dart:async';
import 'dart:convert';

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_api_key.dart';
import 'package:bayhop/transit/google_routes_common.dart' as routes_common;
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

enum TransitRoutingPreference {
  fewerTransfers('FEWER_TRANSFERS'),
  lessWalking('LESS_WALKING');

  const TransitRoutingPreference(this.apiValue);

  final String apiValue;
}

abstract class TransitRouteClient {
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  });

  void close();
}

class GoogleRoutesTransitException implements Exception {
  const GoogleRoutesTransitException(this.message);

  final String message;

  @override
  String toString() => 'GoogleRoutesTransitException: $message';
}

class GoogleRoutesTransitClient implements TransitRouteClient {
  GoogleRoutesTransitClient({
    http.Client? httpClient,
    String? apiKey,
    this.baseUrl = 'https://routes.googleapis.com',
    this.timeout = const Duration(seconds: 8),
  }) : apiKey = googleRoutesApiKey(explicit: apiKey),
       _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  static const defaultFieldMask =
      'routes.duration,'
      'routes.travelAdvisory.transitFare,'
      'routes.legs.steps.travelMode,'
      'routes.legs.steps.staticDuration,'
      'routes.legs.steps.transitDetails';

  final http.Client _httpClient;
  final bool _ownsClient;
  final String apiKey;
  final String baseUrl;
  final Duration timeout;

  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const GoogleRoutesTransitException(
        'GOOGLE_MAPS_API_KEY or GOOGLE_ROUTES_API_KEY is required for '
        'transit route timing.',
      );
    }

    try {
      final decoded = await http_json.fetchJson(
        send: () => _httpClient.post(
          http_json.resolveApiPath(baseUrl, '/directions/v2:computeRoutes'),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': key,
            'X-Goog-FieldMask': defaultFieldMask,
          },
          body: jsonEncode(
            _requestBody(
              origin: origin,
              destination: destination,
              departureTime: departureTime,
              routingPreference: routingPreference,
            ),
          ),
        ),
        timeout: timeout,
        onErrorResponse: (response) => GoogleRoutesTransitException(
          routes_common.routesErrorMessage(response),
        ),
      );

      return _journeyFromResponse(
        decoded,
        originName: originName,
        destinationName: destinationName,
        fallbackDeparture: departureTime,
      );
    } on GoogleRoutesTransitException {
      rethrow;
    } on TimeoutException {
      throw const GoogleRoutesTransitException(
        'Google Routes request timed out',
      );
    } on FormatException {
      throw const GoogleRoutesTransitException(
        'Google Routes returned invalid JSON',
      );
    } on Object catch (error) {
      throw GoogleRoutesTransitException(
        'Google Routes request failed: $error',
      );
    }
  }

  @override
  void close() {
    if (_ownsClient) _httpClient.close();
  }
}

class GoogleRoutesTransitJourney {
  const GoogleRoutesTransitJourney({
    required this.from,
    required this.to,
    required this.departClock,
    required this.arriveClock,
    required this.durationMinutes,
    required this.changes,
    required this.legs,
    this.fare = '',
    this.departureDateTime,
    this.arrivalDateTime,
  });

  final String from;
  final String to;
  final String departClock;
  final String arriveClock;
  final int durationMinutes;
  final int changes;
  final String fare;
  final List<GoogleRoutesTransitLeg> legs;
  final DateTime? departureDateTime;
  final DateTime? arrivalDateTime;

  Map<String, Object?> toTransitJourneyJson({
    bool recommended = true,
    String tag = 'Planner-backed',
  }) {
    return {
      'recommended': recommended,
      'tag': tag,
      'from': from,
      'to': to,
      'depart': departClock,
      'arrive': arriveClock,
      'duration': durationMinutes,
      'changes': changes,
      'fare': fare,
      'crowd': 'Some seats',
      'legs': [for (final leg in legs) leg.toTransitJourneyJson()],
    }..removeWhere((_, value) => value == null || value == '');
  }

  String toPromptFacts({String? label}) {
    final routeLabel = label ?? '$from to $to';
    final changeLabel = switch (changes) {
      0 => 'direct',
      1 => '1 change',
      _ => '$changes changes',
    };
    return 'Planner-backed route facts for $routeLabel: '
        'depart $departClock; arrive $arriveClock; '
        'duration $durationMinutes min; $changeLabel; '
        '${fare.isEmpty ? '' : 'fare $fare; '}'
        'legs ${legs.map((leg) => leg.toPromptFacts()).join(' | ')}. '
        'Use these TransitJourney fields exactly.';
  }
}

class GoogleRoutesTransitLeg {
  const GoogleRoutesTransitLeg._({
    required this.type,
    required this.durationMinutes,
    this.lineId = '',
    this.from = '',
    this.to = '',
    this.station = '',
    this.stopCount,
    this.lineColor = '',
    this.lineLabel = '',
    this.operatorName = '',
  });

  const GoogleRoutesTransitLeg.ride({
    required int durationMinutes,
    required String lineId,
    required String from,
    required String to,
    int? stopCount,
    String lineColor = '',
    String lineLabel = '',
    String operatorName = '',
  }) : this._(
         type: 'ride',
         durationMinutes: durationMinutes,
         lineId: lineId,
         from: from,
         to: to,
         stopCount: stopCount,
         lineColor: lineColor,
         lineLabel: lineLabel,
         operatorName: operatorName,
       );

  const GoogleRoutesTransitLeg.walk({
    required int durationMinutes,
    required String to,
  }) : this._(
         type: 'walk',
         durationMinutes: durationMinutes,
         to: to,
       );

  const GoogleRoutesTransitLeg.change({
    required int durationMinutes,
    required String station,
  }) : this._(
         type: 'change',
         durationMinutes: durationMinutes,
         station: station,
       );

  final String type;
  final String lineId;
  final String from;
  final String to;
  final String station;
  final int durationMinutes;
  final int? stopCount;
  final String lineColor;
  final String lineLabel;
  final String operatorName;

  Map<String, Object?> toTransitJourneyJson() {
    return {
      'type': type,
      'line': lineId,
      'from': from,
      'to': to,
      'station': station,
      'mins': durationMinutes,
      'stops': stopCount,
      'lineColor': lineColor,
      'lineLabel': lineLabel,
      'operatorName': operatorName,
    }..removeWhere((_, value) => value == null || value == '');
  }

  String toPromptFacts() {
    return switch (type) {
      'ride' =>
        'ride ${lineId.isEmpty ? regionalTransitLineId : lineId}'
            '${_rideLineFacts()} from $from '
            'to $to for $durationMinutes min'
            '${stopCount == null ? '' : ' ($stopCount stops)'}',
      'walk' => 'walk to $to for $durationMinutes min',
      'change' => 'change at $station for $durationMinutes min',
      _ => '$type for $durationMinutes min',
    };
  }

  String _rideLineFacts() {
    final parts = [
      if (lineLabel.isNotEmpty) 'lineLabel $lineLabel',
      if (operatorName.isNotEmpty) 'operatorName $operatorName',
      if (lineColor.isNotEmpty) 'lineColor $lineColor',
    ];
    return parts.isEmpty ? '' : ' (${parts.join(', ')})';
  }
}

Map<String, Object?> _requestBody({
  required LocationCoordinate origin,
  required LocationCoordinate destination,
  DateTime? departureTime,
  TransitRoutingPreference? routingPreference,
}) {
  final body = <String, Object?>{
    'origin': routes_common.waypoint(origin),
    'destination': routes_common.waypoint(destination),
    'travelMode': 'TRANSIT',
    if (departureTime != null)
      'departureTime': departureTime.toUtc().toIso8601String(),
    if (routingPreference != null)
      'transitPreferences': {'routingPreference': routingPreference.apiValue},
  };
  return body;
}

GoogleRoutesTransitJourney _journeyFromResponse(
  Object? data, {
  required String originName,
  required String destinationName,
  required DateTime? fallbackDeparture,
}) {
  final routes = json_util.strictMapList(json_util.map(data)['routes']);
  if (routes.isEmpty) {
    throw const GoogleRoutesTransitException(
      'Google Routes did not return a transit route',
    );
  }

  final route = routes.first;
  final legs = <GoogleRoutesTransitLeg>[];
  DateTime? firstTransitDeparture;
  DateTime? lastTransitArrival;
  DateTime? previousRideArrival;
  var leadingWalkMinutes = 0;
  var trailingWalkMinutes = 0;
  var hasSeenRide = false;
  var pendingWalkSeconds = 0.0;

  // Google returns one WALK step per turn maneuver; each contiguous walking
  // stretch collapses into a single leg with its total time, labeled by
  // where it leads rather than by a turn instruction.
  void flushWalk(String to) {
    if (pendingWalkSeconds <= 0) return;
    final minutes = routes_common.minutesFromSeconds(pendingWalkSeconds);
    pendingWalkSeconds = 0;
    legs.add(
      GoogleRoutesTransitLeg.walk(
        durationMinutes: minutes,
        to: to.trim().isEmpty ? 'next stop' : to,
      ),
    );
    if (hasSeenRide) {
      trailingWalkMinutes += minutes;
    } else {
      leadingWalkMinutes += minutes;
    }
  }

  for (final routeLeg in json_util.strictMapList(route['legs'])) {
    for (final step in json_util.strictMapList(routeLeg['steps'])) {
      final transitDetails = json_util.map(step['transitDetails']);
      if (transitDetails.isEmpty) {
        final travelMode = json_util.trimmedString(step['travelMode']);
        if (travelMode.toUpperCase() != 'WALK') continue;
        pendingWalkSeconds += _stepDurationSeconds(step);
        continue;
      }

      final parsed = _rideLegFromStep(step, transitDetails);
      flushWalk(parsed.leg.from);
      // trailingWalkMinutes holds the walking since the previous ride here,
      // so the wait leg covers only the gap left after the transfer walk.
      _addTransferWaitIfNeeded(
        legs,
        parsed,
        previousRideArrival,
        walkedMinutes: trailingWalkMinutes,
      );
      legs.add(parsed.leg);
      firstTransitDeparture ??= parsed.departureTime;
      lastTransitArrival = parsed.arrivalTime ?? lastTransitArrival;
      previousRideArrival = parsed.arrivalTime;
      hasSeenRide = true;
      trailingWalkMinutes = 0;
    }
  }
  flushWalk(destinationName);

  if (legs.isEmpty) {
    throw const GoogleRoutesTransitException(
      'Google Routes did not return transit route steps',
    );
  }

  final durationMinutes = _routeDurationMinutes(route, legs);
  final departureDateTime =
      firstTransitDeparture?.subtract(Duration(minutes: leadingWalkMinutes)) ??
      fallbackDeparture;
  final arrivalDateTime =
      lastTransitArrival?.add(Duration(minutes: trailingWalkMinutes)) ??
      departureDateTime?.add(Duration(minutes: durationMinutes));

  return GoogleRoutesTransitJourney(
    from: originName,
    to: destinationName,
    departClock: _clock(departureDateTime),
    arriveClock: _clock(arrivalDateTime),
    durationMinutes: durationMinutes,
    changes: _changeCount(legs),
    fare: routes_common.fareText(route),
    legs: legs,
    departureDateTime: departureDateTime,
    arrivalDateTime: arrivalDateTime,
  );
}

void _addTransferWaitIfNeeded(
  List<GoogleRoutesTransitLeg> legs,
  _ParsedTransitLeg nextRide,
  DateTime? previousRideArrival, {
  required int walkedMinutes,
}) {
  GoogleRoutesTransitLeg? previousRide;
  for (final leg in legs.reversed) {
    if (leg.type == 'ride') {
      previousRide = leg;
      break;
    }
  }
  if (previousRide == null) return;

  final gapMinutes = _minutesBetween(
    previousRideArrival,
    nextRide.departureTime,
  );
  if (gapMinutes == null) return;

  // A transfer walk consumes part of the gap; only the remainder is spent
  // waiting at the boarding stop.
  final waitMinutes = gapMinutes - walkedMinutes;
  if (waitMinutes <= 0) return;

  legs.add(
    GoogleRoutesTransitLeg.change(
      durationMinutes: waitMinutes,
      station: _transferStation(previousRide, nextRide.leg),
    ),
  );
}

String _transferStation(
  GoogleRoutesTransitLeg previousRide,
  GoogleRoutesTransitLeg nextRide,
) {
  if (nextRide.from.isNotEmpty) return nextRide.from;
  if (previousRide.to.isNotEmpty) return previousRide.to;
  return 'transfer stop';
}

int _routeDurationMinutes(
  Map<String, Object?> route,
  List<GoogleRoutesTransitLeg> legs,
) {
  final routeDuration = routes_common.durationMinutes(route['duration']);
  if (routeDuration > 0) return routeDuration;
  return legs.fold<int>(0, (total, leg) => total + leg.durationMinutes);
}

int _changeCount(List<GoogleRoutesTransitLeg> legs) {
  final rides = legs.where((leg) => leg.type == 'ride').length;
  return rides <= 1 ? 0 : rides - 1;
}

_ParsedTransitLeg _rideLegFromStep(
  Map<String, Object?> step,
  Map<String, Object?> transitDetails,
) {
  final stopDetails = json_util.map(transitDetails['stopDetails']);
  final departureStop = json_util.map(stopDetails['departureStop']);
  final arrivalStop = json_util.map(stopDetails['arrivalStop']);
  final line = json_util.map(transitDetails['transitLine']);
  final vehicle = json_util.map(line['vehicle']);
  final lineId = transitLineIdFor(line, vehicle);
  final style = regionalLineIds.contains(lineId)
      ? transitLineStyleFor(line)
      : null;
  final departureTime = _dateTime(stopDetails['departureTime']);
  final rawArrivalTime = _dateTime(stopDetails['arrivalTime']);
  final durationMinutes =
      _minutesBetween(departureTime, rawArrivalTime) ??
      _stepDurationMinutes(step);
  final arrivalTime =
      rawArrivalTime != null &&
          departureTime != null &&
          rawArrivalTime.isAfter(departureTime)
      ? rawArrivalTime
      : departureTime?.add(Duration(minutes: durationMinutes));

  return _ParsedTransitLeg(
    departureTime: departureTime,
    arrivalTime: arrivalTime,
    leg: GoogleRoutesTransitLeg.ride(
      durationMinutes: durationMinutes,
      lineId: lineId,
      from: json_util.trimmedString(departureStop['name']),
      to: json_util.trimmedString(arrivalStop['name']),
      stopCount: json_util.strictNullableInteger(transitDetails['stopCount']),
      lineColor: style?.colorHex ?? '',
      lineLabel: style?.label ?? '',
      operatorName: style?.operatorName ?? '',
    ),
  );
}

class _ParsedTransitLeg {
  const _ParsedTransitLeg({
    required this.leg,
    this.departureTime,
    this.arrivalTime,
  });

  final GoogleRoutesTransitLeg leg;
  final DateTime? departureTime;
  final DateTime? arrivalTime;
}

int _stepDurationMinutes(Map<String, Object?> step) {
  final staticDuration = routes_common.durationMinutes(step['staticDuration']);
  if (staticDuration > 0) return staticDuration;
  final duration = routes_common.durationMinutes(step['duration']);
  return duration <= 0 ? 1 : duration;
}

double _stepDurationSeconds(Map<String, Object?> step) {
  final staticSeconds = routes_common.durationSeconds(step['staticDuration']);
  if (staticSeconds > 0) return staticSeconds;
  final seconds = routes_common.durationSeconds(step['duration']);
  // Keep the old at-least-a-minute floor for steps with no duration at all.
  return seconds <= 0 ? 60 : seconds;
}

int? _minutesBetween(DateTime? depart, DateTime? arrive) {
  if (depart == null || arrive == null) return null;
  final seconds = arrive.difference(depart).inSeconds;
  if (seconds <= 0) return null;
  return (seconds / 60).round();
}

DateTime? _dateTime(Object? value) {
  final text = json_util.trimmedString(value);
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}

String _clock(DateTime? value) {
  if (value == null) return '--:--';
  final local = value.isUtc ? value.toLocal() : value;
  return '${local.hour}:${local.minute.toString().padLeft(2, '0')}';
}
