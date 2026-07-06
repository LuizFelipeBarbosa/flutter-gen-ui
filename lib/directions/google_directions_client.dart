import 'dart:async';
import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/encoded_polyline.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/fare_format.dart';
import 'package:bayhop/transit/google_routes_api_key.dart';
import 'package:bayhop/transit/transit_lines.dart';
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
      final response = await _httpClient
          .post(
            _uri('/directions/v2:computeRoutes'),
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
          )
          .timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GoogleDirectionsException(_errorMessage(response));
      }

      return _routeFromResponse(jsonDecode(response.body), mode: mode);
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

  Uri _uri(String path) {
    final root = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$root$path');
  }
}

Map<String, Object?> _requestBody({
  required LocationCoordinate origin,
  required LocationCoordinate destination,
  required DirectionsTravelMode mode,
  DateTime? departureTime,
}) {
  return {
    'origin': _waypoint(origin),
    'destination': _waypoint(destination),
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

Map<String, Object?> _waypoint(LocationCoordinate coordinate) {
  return {
    'location': {
      'latLng': {
        'latitude': coordinate.latitude,
        'longitude': coordinate.longitude,
      },
    },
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

  final steps = <DirectionsRouteStep>[
    for (final leg in json_util.strictMapList(route['legs']))
      for (final step in json_util.strictMapList(leg['steps']))
        ?_stepFrom(step),
  ];

  var durationMinutes = _durationMinutes(route['duration']);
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
    fare: _fare(route),
    steps: steps,
    overviewPoints: overviewPoints,
  );
}

DirectionsRouteStep? _stepFrom(Map<String, Object?> step) {
  final points = decodeEncodedPolyline(
    json_util.trimmedString(json_util.map(step['polyline'])['encodedPolyline']),
  );
  final durationMinutes = _durationMinutes(step['staticDuration']);
  final transitDetails = json_util.map(step['transitDetails']);

  if (transitDetails.isEmpty) {
    if (points.length < 2) return null;
    final travelMode = json_util
        .trimmedString(step['travelMode'])
        .toUpperCase();
    return DirectionsRouteStep(
      travelMode: travelMode.isEmpty ? 'WALK' : travelMode,
      points: points,
      durationMinutes: durationMinutes,
    );
  }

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

String _fare(Map<String, Object?> route) {
  final fare = json_util.map(
    json_util.map(route['travelAdvisory'])['transitFare'],
  );
  final localizedText = json_util.trimmedString(
    json_util.map(fare['localizedText'])['text'],
  );
  if (localizedText.isNotEmpty) return localizedText;

  final units = int.tryParse(json_util.trimmedString(fare['units']));
  final nanos = json_util.integer(fare['nanos']);
  if (units == null && nanos == 0) return '';

  final value = (units ?? 0) + nanos / 1000000000;
  return formatFareAmount(
    value,
    currencyCode: json_util.trimmedString(fare['currencyCode']),
  );
}

int _durationMinutes(Object? value) {
  final text = json_util.trimmedString(value);
  final match = RegExp(r'^(-?\d+(?:\.\d+)?)s$').firstMatch(text);
  if (match == null) return 0;
  final seconds = double.tryParse(match.group(1) ?? '') ?? 0;
  if (seconds <= 0) return 0;
  return (seconds / 60).ceil();
}

String _errorMessage(http.Response response) {
  try {
    final error = json_util.map(
      json_util.map(jsonDecode(response.body))['error'],
    );
    final message = json_util.trimmedString(error['message']);
    if (message.isNotEmpty) return message;
  } on Object {
    // Fall through to status code.
  }
  return 'Google Routes HTTP ${response.statusCode}';
}
