import 'dart:convert';

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

const Map<String, String> fareCurrencySymbols = {
  'USD': r'$',
  'GBP': '£',
  'EUR': '€',
  'JPY': '¥',
  'CNY': '¥',
  'KRW': '₩',
  'INR': '₹',
  'BRL': r'R$',
  'CAD': r'CA$',
  'AUD': r'A$',
  'NZD': r'NZ$',
  'HKD': r'HK$',
  'SGD': r'S$',
  'TWD': r'NT$',
  'MXN': r'MX$',
};

const Set<String> _zeroDecimalCurrencies = {'JPY', 'KRW', 'VND'};

String formatFareAmount(double amount, {String currencyCode = ''}) {
  final code = currencyCode.trim().toUpperCase();
  final text = _zeroDecimalCurrencies.contains(code)
      ? amount.round().toString()
      : amount.toStringAsFixed(2);
  if (fareCurrencySymbols[code] case final symbol?) return '$symbol$text';
  return code.isEmpty ? '\$$text' : '$text $code';
}

String googleRoutesApiKey({
  String? explicit,
  String routesKey = const String.fromEnvironment('GOOGLE_ROUTES_API_KEY'),
  String mapsKey = const String.fromEnvironment('GOOGLE_MAPS_API_KEY'),
}) {
  final explicitKey = explicit?.trim();
  if (explicitKey != null && explicitKey.isNotEmpty) return explicitKey;
  return routesKey.isNotEmpty ? routesKey : mapsKey;
}

Map<String, Object?> waypoint(LocationCoordinate coordinate) => {
  'location': {
    'latLng': {
      'latitude': coordinate.latitude,
      'longitude': coordinate.longitude,
    },
  },
};

double durationSeconds(Object? value) {
  final match = RegExp(
    r'^(-?\d+(?:\.\d+)?)s$',
  ).firstMatch(json_util.trimmedString(value));
  if (match == null) return 0;
  final seconds = double.tryParse(match.group(1) ?? '') ?? 0;
  return seconds <= 0 ? 0 : seconds;
}

int durationMinutes(Object? value) =>
    minutesFromSeconds(durationSeconds(value));

int minutesFromSeconds(double seconds) =>
    seconds <= 0 ? 0 : (seconds / 60).ceil();

String fareText(Map<String, Object?> route) {
  final fare = json_util.map(
    json_util.map(route['travelAdvisory'])['transitFare'],
  );
  final localized = json_util.trimmedString(
    json_util.map(fare['localizedText'])['text'],
  );
  if (localized.isNotEmpty) return localized;

  final units = int.tryParse(json_util.trimmedString(fare['units']));
  final nanos = json_util.integer(fare['nanos']);
  if (units == null && nanos == 0) return '';
  return formatFareAmount(
    (units ?? 0) + nanos / 1000000000,
    currencyCode: json_util.trimmedString(fare['currencyCode']),
  );
}

String routesErrorMessage(http.Response response) {
  try {
    final msg = json_util.trimmedString(
      json_util.map(
        json_util.map(jsonDecode(response.body))['error'],
      )['message'],
    );
    if (msg.isNotEmpty) return msg;
  } on Object {
    // Fall through to status code.
  }
  return 'Google Routes HTTP ${response.statusCode}';
}
