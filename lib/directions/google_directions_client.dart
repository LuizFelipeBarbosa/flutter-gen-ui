import 'dart:convert';
import 'dart:math' as math;

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/encoded_polyline.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_common.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/util/http_json.dart';
import 'package:bayhop/util/json.dart';
import 'package:http/http.dart' as http;

abstract class DirectionsClient {
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  });
  void close();
}

class GoogleDirectionsException implements Exception {
  const GoogleDirectionsException(this.message);
  final String message;
  @override
  String toString() => 'GoogleDirectionsException: $message';
}

class GoogleDirectionsClient extends JsonHttpClient<GoogleDirectionsException>
    implements DirectionsClient {
  GoogleDirectionsClient({
    super.httpClient,
    String? apiKey,
    this.baseUrl = 'https://routes.googleapis.com',
    super.timeout = const Duration(seconds: 8),
  }) : apiKey = googleRoutesApiKey(explicit: apiKey);
  static const baseFieldMask =
      'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline';
  static const transitFieldMask =
      '$baseFieldMask,routes.travelAdvisory.transitFare,'
      'routes.legs.steps.travelMode,routes.legs.steps.staticDuration,'
      'routes.legs.steps.polyline.encodedPolyline,'
      'routes.legs.steps.transitDetails.transitLine,'
      'routes.legs.steps.transitDetails.stopDetails,'
      'routes.legs.steps.transitDetails.headsign';
  final String apiKey;
  final String baseUrl;
  @override
  GoogleDirectionsException buildException(String message, {int? statusCode}) =>
      .new(message);
  @override
  GoogleDirectionsException errorForResponse(http.Response response) =>
      .new(routesErrorMessage(response));
  @override
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const GoogleDirectionsException(
        'GOOGLE_MAPS_API_KEY or GOOGLE_ROUTES_API_KEY is required for '
        'directions.',
      );
    }
    final data = await requestJson(
      () => httpClient.post(
        resolveApiPath(baseUrl, '/directions/v2:computeRoutes'),
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': key,
          'X-Goog-FieldMask': mode == .transit
              ? transitFieldMask
              : baseFieldMask,
        },
        body: jsonEncode({
          'origin': waypoint(origin),
          'destination': waypoint(destination),
          'travelMode': mode.apiValue,
          if (mode == .drive) 'routingPreference': 'TRAFFIC_AWARE',
          if (mode == .transit && departureTime != null)
            'departureTime': departureTime.toUtc().toIso8601String(),
        }),
      ),
      timeoutMessage: 'Directions request timed out',
      formatMessage: 'Google Routes returned invalid JSON',
      networkPrefix: 'Directions request failed',
    );
    final routes = strictMapList(map(data)['routes']);
    if (routes.isEmpty) {
      throw GoogleDirectionsException(
        'No ${mode.name} route found for this trip',
      );
    }
    final r = routes.first;
    final ov = _poly(r);
    if (ov.length < 2) {
      throw const GoogleDirectionsException(
        'Google Routes returned no route geometry',
      );
    }
    final steps = _stepsFrom(r);
    final mins = durationMinutes(r['duration']);
    return DirectionsRoute(
      mode: mode,
      durationMinutes: math.max(
        1,
        mins > 0 ? mins : steps.fold(0, (t, s) => t + s.durationMinutes),
      ),
      distanceMeters: integer(r['distanceMeters']),
      fare: fareText(r),
      steps: steps,
      overviewPoints: ov,
    );
  }
}

typedef _Pts = List<LocationCoordinate>;
List<DirectionsRouteStep> _stepsFrom(JsonObject route) {
  final steps = <DirectionsRouteStep>[];
  var m = '';
  var sec = 0.0;
  var pts = <LocationCoordinate>[];
  void flush() {
    if (sec > 0 || pts.length >= 2) {
      final dm = minutesFromSeconds(sec);
      steps.add(.new(travelMode: m, points: pts, durationMinutes: dm));
    }
    sec = 0;
    pts = [];
  }

  for (final leg in strictMapList(route['legs'])) {
    for (final s in strictMapList(leg['steps'])) {
      final sp = _poly(s);
      final td = map(s['transitDetails']);
      if (td.isNotEmpty) {
        flush();
        steps.add(_transit(s, td, sp));
        continue;
      }
      final next = trimmedString(s['travelMode'], 'WALK').toUpperCase();
      if (next != m) flush();
      m = next;
      sec += durationSeconds(s['staticDuration']);
      pts.addAll(sp);
    }
  }
  flush();
  return steps;
}

DirectionsRouteStep _transit(JsonObject s, JsonObject td, _Pts pts) {
  final stops = map(td['stopDetails']);
  final line = map(td['transitLine']);
  final dep = map(stops['departureStop']);
  final arr = map(stops['arrivalStop']);
  final id = transitLineIdFor(line, map(line['vehicle']));
  final st = regionalLineIds.contains(id) ? transitLineStyleFor(line) : null;
  final depTime = DateTime.tryParse(trimmedString(stops['departureTime']));
  final arrTime = DateTime.tryParse(trimmedString(stops['arrivalTime']));
  final spanMins = depTime != null && arrTime != null
      ? (arrTime.difference(depTime).inSeconds / 60).round()
      : 0;
  final rawMins = spanMins > 0
      ? spanMins
      : durationMinutes(s['staticDuration']) > 0
      ? durationMinutes(s['staticDuration'])
      : durationMinutes(s['duration']);
  return DirectionsRouteStep(
    travelMode: 'TRANSIT',
    points: pts,
    durationMinutes: math.max(1, rawMins),
    transitLineId: id,
    transitLineColorHex: st?.colorHex ?? '',
    transitLineLabel: st?.label ?? '',
    transitOperatorName: st?.operatorName ?? '',
    transitHeadsign: nullableTrimmedString(td['headsign']),
    departureStopName: nullableTrimmedString(dep['name']),
    arrivalStopName: nullableTrimmedString(arr['name']),
    departureStopLocation: _loc(dep),
    arrivalStopLocation: _loc(arr),
  );
}

_Pts _poly(JsonObject m) =>
    decodeEncodedPolyline(trimmedString(map(m['polyline'])['encodedPolyline']));
LocationCoordinate? _loc(JsonObject s) =>
    switch (map(map(s['location'])['latLng'])) {
      {'latitude': final num a, 'longitude': final num b} => .new(
        latitude: a.toDouble(),
        longitude: b.toDouble(),
      ),
      _ => null,
    };
