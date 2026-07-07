import 'dart:convert';

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/fare_format.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

/// The computeRoutes waypoint JSON for [coordinate].
Map<String, Object?> waypoint(LocationCoordinate coordinate) {
  return {
    'location': {
      'latLng': {
        'latitude': coordinate.latitude,
        'longitude': coordinate.longitude,
      },
    },
  };
}

/// Seconds from a Routes API duration string like `123s`; 0 when the value
/// is missing, malformed, or non-positive.
double durationSeconds(Object? value) {
  final text = json_util.trimmedString(value);
  final match = RegExp(r'^(-?\d+(?:\.\d+)?)s$').firstMatch(text);
  if (match == null) return 0;
  final seconds = double.tryParse(match.group(1) ?? '') ?? 0;
  return seconds <= 0 ? 0 : seconds;
}

/// Ceiling minutes from a Routes API duration string like `123s`; 0 when
/// the value is missing, malformed, or non-positive.
int durationMinutes(Object? value) =>
    minutesFromSeconds(durationSeconds(value));

/// Ceiling display minutes for an accumulated duration in seconds.
int minutesFromSeconds(double seconds) =>
    seconds <= 0 ? 0 : (seconds / 60).ceil();

/// The route's localized transit fare text, or a formatted units+nanos
/// amount; empty when the route carries no fare.
String fareText(Map<String, Object?> route) {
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

/// The `error.message` from a Routes API error body, falling back to the
/// HTTP status code.
String routesErrorMessage(http.Response response) {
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
