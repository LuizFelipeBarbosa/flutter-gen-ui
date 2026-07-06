import 'dart:async';
import 'dart:convert';

import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

/// A place resolved from reverse geocoding coordinates.
class ReverseGeocodedPlace {
  /// Creates a [ReverseGeocodedPlace].
  const ReverseGeocodedPlace({
    this.city,
    this.locality,
    this.principalSubdivision,
    this.countryName,
    this.countryCode,
  });

  /// City name, when available.
  final String? city;

  /// Locality name, when available.
  final String? locality;

  /// Principal subdivision (e.g. state or province), when available.
  final String? principalSubdivision;

  /// Country name, when available.
  final String? countryName;

  /// ISO country code, when available.
  final String? countryCode;

  /// The best available city-like label, preferring [city] then [locality].
  /// Returns null when neither is available.
  String? get bestCityLabel {
    final cityLabel = _nonEmpty(city);
    if (cityLabel != null) return cityLabel;
    return _nonEmpty(locality);
  }
}

/// Keyless client for the BigDataCloud reverse geocoding API.
///
/// This client never throws: any timeout, network error, non-200 response,
/// or malformed body results in a null return so callers can gracefully
/// degrade instead of surfacing an error.
class ReverseGeocodingClient {
  /// Creates a [ReverseGeocodingClient].
  ReverseGeocodingClient({
    http.Client? httpClient,
    this.baseUrl = 'https://api.bigdatacloud.net',
    this.timeout = const Duration(seconds: 8),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsHttpClient;

  /// Base URL for the BigDataCloud reverse geocoding API.
  final String baseUrl;

  /// Timeout applied to each reverse geocoding request.
  final Duration timeout;

  /// Looks up the place at [latitude]/[longitude].
  ///
  /// Returns null on any failure instead of throwing.
  Future<ReverseGeocodedPlace?> lookup({
    required double latitude,
    required double longitude,
  }) async {
    final uri = _uri('/data/reverse-geocode-client').replace(
      queryParameters: {
        'latitude': '$latitude',
        'longitude': '$longitude',
        'localityLanguage': 'en',
      },
    );

    try {
      final response = await _httpClient.get(uri).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final decoded = jsonDecode(_responseBody(response));
      final data = json_util.map(decoded);
      return ReverseGeocodedPlace(
        city: json_util.nullableTrimmedString(data['city']),
        locality: json_util.nullableTrimmedString(data['locality']),
        principalSubdivision: json_util.nullableTrimmedString(
          data['principalSubdivision'],
        ),
        countryName: json_util.nullableTrimmedString(data['countryName']),
        countryCode: json_util.nullableTrimmedString(data['countryCode']),
      );
    } on Object {
      return null;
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

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}
