import 'dart:async';
import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/encoded_polyline.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_api_key.dart';
import 'package:bayhop/transit/google_routes_common.dart' as routes_common;
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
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

/// Fetches walk/drive/transit routes with polyline geometry from the Google
/// Routes API (computeRoutes v2).
class GoogleDirectionsClient implements DirectionsClient {
  GoogleDirectionsClient({
    http.Client? httpClient,
    String? apiKey,
    this.baseUrl = 'https://routes.googleapis.com',
    this.timeout = const Duration(seconds: 8),
  }) : apiKey = googleRoutesApiKey(explicit: apiKey),
       _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  static const baseFieldMask =
      'routes.duration,'
      'routes.distanceMeters,'
      'routes.polyline.encodedPolyline';

  static const transitFieldMask =
      '$baseFieldMask,'
      'routes.travelAdvisory.transitFare,'
      'routes.legs.steps.travelMode,'
      'routes.legs.steps.staticDuration,'
      'routes.legs.steps.polyline.encodedPolyline,'
      'routes.legs.steps.transitDetails.transitLine,'
      'routes.legs.steps.transitDetails.stopDetails,'
      'routes.legs.steps.transitDetails.headsign';

  final http.Client _httpClient;
  final bool _ownsClient;
  final String apiKey;
  final String baseUrl;
  final Duration timeout;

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

    try {
      final decoded = await http_json.fetchJson(
        send: () => _httpClient.post(
          http_json.resolveApiPath(baseUrl, '/directions/v2:computeRoutes'),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': key,
            'X-Goog-FieldMask': mode == DirectionsTravelMode.transit
                ? transitFieldMask
                : baseFieldMask,
          },
          body: jsonEncode(
            _requestBody(
              origin: origin,
              destination: destination,
              mode: mode,
              departureTime: departureTime,
            ),
          ),
        ),
        timeout: timeout,
        onErrorResponse: (response) => GoogleDirectionsException(
          routes_common.routesErrorMessage(response),
        ),
      );

      return _routeFromResponse(decoded, mode: mode);
    } on GoogleDirectionsException {
      rethrow;
    } on TimeoutException {
      throw const GoogleDirectionsException('Directions request timed out');
    } on FormatException {
      throw const GoogleDirectionsException(
        'Google Routes returned invalid JSON',
      );
    } on Object catch (error) {
      throw GoogleDirectionsException('Directions request failed: $error');
    }
  }

  @override
  void close() {
    if (_ownsClient) _httpClient.close();
  }
}

Map<String, Object?> _requestBody({
  required LocationCoordinate origin,
  required LocationCoordinate destination,
  required DirectionsTravelMode mode,
  DateTime? departureTime,
}) {
  return {
    'origin': routes_common.waypoint(origin),
    'destination': routes_common.waypoint(destination),
    'travelMode': mode.apiValue,
    // routingPreference is rejected with a 400 for WALK and TRANSIT.
    if (mode == DirectionsTravelMode.drive)
      'routingPreference': 'TRAFFIC_AWARE',
    // departureTime is rejected for DRIVE without a routing preference and
    // meaningless for WALK; a past departureTime is rejected outright.
    if (mode == DirectionsTravelMode.transit && departureTime != null)
      'departureTime': departureTime.toUtc().toIso8601String(),
  };
}

DirectionsRoute _routeFromResponse(
  Object? data, {
  required DirectionsTravelMode mode,
}) {
  final routes = json_util.strictMapList(json_util.map(data)['routes']);
  if (routes.isEmpty) {
    throw GoogleDirectionsException(
      'No ${mode.name} route found for this trip',
    );
  }

  final route = routes.first;
  final overviewPoints = decodeEncodedPolyline(
    json_util.trimmedString(
      json_util.map(route['polyline'])['encodedPolyline'],
    ),
  );
  if (overviewPoints.length < 2) {
    throw const GoogleDirectionsException(
      'Google Routes returned no route geometry',
    );
  }

  final steps = _stepsFrom(route);

  var durationMinutes = routes_common.durationMinutes(route['duration']);
  if (durationMinutes <= 0) {
    durationMinutes = steps.fold(
      0,
      (total, step) => total + step.durationMinutes,
    );
  }

  return DirectionsRoute(
    mode: mode,
    durationMinutes: durationMinutes < 1 ? 1 : durationMinutes,
    distanceMeters: json_util.integer(route['distanceMeters']),
    fare: routes_common.fareText(route),
    steps: steps,
    overviewPoints: overviewPoints,
  );
}

/// Google returns one non-transit step per turn maneuver; each contiguous
/// walk (or drive) stretch collapses into a single step carrying the full
/// stretch geometry and its total time.
List<DirectionsRouteStep> _stepsFrom(Map<String, Object?> route) {
  final steps = <DirectionsRouteStep>[];
  var stretchMode = '';
  var stretchSeconds = 0.0;
  var stretchPoints = <LocationCoordinate>[];

  void flushStretch() {
    if (stretchPoints.length >= 2) {
      steps.add(
        DirectionsRouteStep(
          travelMode: stretchMode,
          points: stretchPoints,
          durationMinutes: routes_common.minutesFromSeconds(stretchSeconds),
        ),
      );
    }
    stretchSeconds = 0;
    stretchPoints = [];
  }

  for (final leg in json_util.strictMapList(route['legs'])) {
    for (final step in json_util.strictMapList(leg['steps'])) {
      final points = decodeEncodedPolyline(
        json_util.trimmedString(
          json_util.map(step['polyline'])['encodedPolyline'],
        ),
      );
      final transitDetails = json_util.map(step['transitDetails']);
      if (transitDetails.isNotEmpty) {
        flushStretch();
        steps.add(_transitStepFrom(step, transitDetails, points));
        continue;
      }

      final travelMode = json_util
          .trimmedString(step['travelMode'])
          .toUpperCase();
      final mode = travelMode.isEmpty ? 'WALK' : travelMode;
      if (mode != stretchMode) flushStretch();
      stretchMode = mode;
      stretchSeconds += routes_common.durationSeconds(step['staticDuration']);
      stretchPoints.addAll(points);
    }
  }
  flushStretch();
  return steps;
}

DirectionsRouteStep _transitStepFrom(
  Map<String, Object?> step,
  Map<String, Object?> transitDetails,
  List<LocationCoordinate> points,
) {
  final durationMinutes = routes_common.durationMinutes(step['staticDuration']);
  final stopDetails = json_util.map(transitDetails['stopDetails']);
  final line = json_util.map(transitDetails['transitLine']);
  final departureStop = json_util.map(stopDetails['departureStop']);
  final arrivalStop = json_util.map(stopDetails['arrivalStop']);
  final lineId = transitLineIdFor(line, json_util.map(line['vehicle']));
  final style = regionalLineIds.contains(lineId)
      ? transitLineStyleFor(line)
      : null;
  return DirectionsRouteStep(
    travelMode: 'TRANSIT',
    points: points,
    durationMinutes: durationMinutes,
    transitLineId: lineId,
    transitLineColorHex: style?.colorHex ?? '',
    transitLineLabel: style?.label ?? '',
    transitOperatorName: style?.operatorName ?? '',
    transitHeadsign: json_util.nullableTrimmedString(
      transitDetails['headsign'],
    ),
    departureStopName: json_util.nullableTrimmedString(departureStop['name']),
    arrivalStopName: json_util.nullableTrimmedString(arrivalStop['name']),
    departureStopLocation: _stopLocation(departureStop),
    arrivalStopLocation: _stopLocation(arrivalStop),
  );
}

LocationCoordinate? _stopLocation(Map<String, Object?> stop) {
  final latLng = json_util.map(json_util.map(stop['location'])['latLng']);
  final latitude = latLng['latitude'];
  final longitude = latLng['longitude'];
  if (latitude is! num || longitude is! num) return null;
  return LocationCoordinate(
    latitude: latitude.toDouble(),
    longitude: longitude.toDouble(),
  );
}
