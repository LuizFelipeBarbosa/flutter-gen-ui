import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Error thrown when an Open-Meteo geocoding request fails.
class GeocodingException implements Exception {
  /// Creates a [GeocodingException] with a human-readable [message].
  const GeocodingException(this.message);

  /// Describes what went wrong.
  final String message;

  @override
  String toString() => 'GeocodingException: $message';
}

/// A city returned by the Open-Meteo geocoding search API.
class GeocodedCity {
  /// Creates a [GeocodedCity].
  const GeocodedCity({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.admin1,
    this.country,
    this.countryCode,
    this.timezone,
    this.population,
  });

  /// Parses a single geocoding result, or returns null when [json] is
  /// missing a required `name`, `latitude`, or `longitude` field.
  static GeocodedCity? tryParse(Map<String, Object?> json) {
    final name = _nullableString(json['name']);
    final latitude = _nullableDouble(json['latitude']);
    final longitude = _nullableDouble(json['longitude']);
    if (name == null || latitude == null || longitude == null) return null;

    return GeocodedCity(
      name: name,
      latitude: latitude,
      longitude: longitude,
      admin1: _nullableString(json['admin1']),
      country: _nullableString(json['country']),
      countryCode: _nullableString(json['country_code']),
      timezone: _nullableString(json['timezone']),
      population: _nullableInt(json['population']),
    );
  }

  /// City name.
  final String name;

  /// First-level administrative division (e.g. state or province), when
  /// available.
  final String? admin1;

  /// Country name, when available.
  final String? country;

  /// ISO country code, when available.
  final String? countryCode;

  /// Latitude in decimal degrees.
  final double latitude;

  /// Longitude in decimal degrees.
  final double longitude;

  /// IANA timezone identifier, when available.
  final String? timezone;

  /// Population, when available.
  final int? population;

  /// A human-readable label such as `'Oakland, California, United States'`,
  /// skipping any missing or duplicate components.
  String get displayLabel {
    final parts = <String>[name];

    final admin = admin1;
    if (admin != null && admin.isNotEmpty && !parts.contains(admin)) {
      parts.add(admin);
    }

    final countryName = country;
    if (countryName != null &&
        countryName.isNotEmpty &&
        !parts.contains(countryName)) {
      parts.add(countryName);
    }

    return parts.join(', ');
  }
}

/// Keyless client for the Open-Meteo geocoding search API.
class OpenMeteoGeocodingClient {
  /// Creates an [OpenMeteoGeocodingClient].
  OpenMeteoGeocodingClient({
    http.Client? httpClient,
    this.baseUrl = 'https://geocoding-api.open-meteo.com',
    this.timeout = const Duration(seconds: 8),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// Base URL for the Open-Meteo geocoding API.
  final String baseUrl;

  /// Timeout applied to each geocoding request.
  final Duration timeout;

  /// Searches for cities matching [query].
  ///
  /// Returns an empty list without making an HTTP request when [query] is
  /// empty or whitespace-only.
  Future<List<GeocodedCity>> searchCities(
    String query, {
    int count = 8,
    String language = 'en',
  }) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) return const [];

    final uri = _uri('/v1/search').replace(
      queryParameters: {
        'name': trimmedQuery,
        'count': '$count',
        'language': language,
        'format': 'json',
      },
    );

    try {
      final response = await _httpClient.get(uri).timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GeocodingException(
          'Open-Meteo geocoding HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(_responseBody(response));
      final results = _mapList(_map(decoded)['results']);

      final cities = <GeocodedCity>[];
      for (final result in results) {
        final city = GeocodedCity.tryParse(result);
        if (city != null) cities.add(city);
      }
      return cities;
    } on GeocodingException {
      rethrow;
    } on TimeoutException {
      throw const GeocodingException(
        'Open-Meteo geocoding request timed out',
      );
    } on FormatException {
      throw const GeocodingException(
        'Open-Meteo geocoding returned invalid JSON',
      );
    } on Object catch (error) {
      throw GeocodingException('Open-Meteo geocoding request failed: $error');
    }
  }

  /// Closes the underlying HTTP client if this client created it.
  void close() {
    if (_ownsHttpClient) _httpClient.close();
  }

  Uri _uri(String path) {
    final root = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    return Uri.parse('$root$path');
  }
}

String _responseBody(http.Response response) {
  return utf8
      .decode(response.bodyBytes)
      .replaceFirst(RegExp(r'^\uFEFF'), '')
      .trim();
}

Map<String, Object?> _map(Object? value) {
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return const {};
}

List<Map<String, Object?>> _mapList(Object? value) {
  if (value is! List) return const [];

  return [
    for (final item in value)
      if (item is Map) _map(item),
  ];
}

String? _nullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

double? _nullableDouble(Object? value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int? _nullableInt(Object? value) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}
