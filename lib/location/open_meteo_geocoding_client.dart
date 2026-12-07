import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

class GeocodingException implements Exception {
  const GeocodingException(this.message);
  final String message;

  @override
  String toString() => 'GeocodingException: $message';
}

class GeocodedCity {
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

  static GeocodedCity? tryParse(Map<String, Object?> json) {
    final name = json_util.nullableTrimmedString(json['name']);
    final lat = json_util.nullableDouble(json['latitude']);
    final lng = json_util.nullableDouble(json['longitude']);
    if (name == null || lat == null || lng == null) return null;
    return GeocodedCity(
      name: name,
      latitude: lat,
      longitude: lng,
      admin1: json_util.nullableTrimmedString(json['admin1']),
      country: json_util.nullableTrimmedString(json['country']),
      countryCode: json_util.nullableTrimmedString(json['country_code']),
      timezone: json_util.nullableTrimmedString(json['timezone']),
      population: json_util.strictNullableInteger(json['population']),
    );
  }

  final String name;
  final String? admin1;
  final String? country;
  final String? countryCode;
  final double latitude;
  final double longitude;
  final String? timezone;
  final int? population;

  String get displayLabel {
    final parts = <String>[name];
    for (final part in [admin1, country]) {
      if (part != null && part.isNotEmpty && !parts.contains(part)) {
        parts.add(part);
      }
    }
    return parts.join(', ');
  }
}

class OpenMeteoGeocodingClient
    extends http_json.JsonHttpClient<GeocodingException> {
  OpenMeteoGeocodingClient({
    super.httpClient,
    this.baseUrl = 'https://geocoding-api.open-meteo.com',
    super.timeout = const Duration(seconds: 8),
  });

  final String baseUrl;

  @override
  GeocodingException buildException(String message, {int? statusCode}) =>
      GeocodingException(message);

  @override
  GeocodingException errorForResponse(http.Response response) =>
      GeocodingException('Open-Meteo geocoding HTTP ${response.statusCode}');

  Future<List<GeocodedCity>> searchCities(
    String query, {
    int count = 8,
    String language = 'en',
  }) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final uri = http_json
        .resolveApiPath(baseUrl, '/v1/search')
        .replace(
          queryParameters: {
            'name': trimmed,
            'count': '$count',
            'language': language,
            'format': 'json',
          },
        );
    final decoded = await requestJson(
      () => httpClient.get(uri),
      timeoutMessage: 'Open-Meteo geocoding request timed out',
      formatMessage: 'Open-Meteo geocoding returned invalid JSON',
      networkPrefix: 'Open-Meteo geocoding request failed',
    );
    final results = json_util.strictMapList(json_util.map(decoded)['results']);
    return [for (final item in results) ?GeocodedCity.tryParse(item)];
  }
}
