import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

class ReverseGeocodedPlace {
  const ReverseGeocodedPlace({
    this.city,
    this.locality,
    this.principalSubdivision,
    this.countryName,
    this.countryCode,
  });

  final String? city;
  final String? locality;
  final String? principalSubdivision;
  final String? countryName;
  final String? countryCode;

  String? get bestCityLabel =>
      json_util.nullableTrimmedString(city) ??
      json_util.nullableTrimmedString(locality);
}

/// Keyless BigDataCloud reverse geocoding client (returns null on any failure).
class ReverseGeocodingClient {
  ReverseGeocodingClient({
    http.Client? httpClient,
    this.baseUrl = 'https://api.bigdatacloud.net',
    this.timeout = const Duration(seconds: 8),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null;

  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final String baseUrl;
  final Duration timeout;

  Future<ReverseGeocodedPlace?> lookup({
    required double latitude,
    required double longitude,
  }) async {
    final uri = http_json
        .resolveApiPath(baseUrl, '/data/reverse-geocode-client')
        .replace(
          queryParameters: {
            'latitude': '$latitude',
            'longitude': '$longitude',
            'localityLanguage': 'en',
          },
        );
    try {
      final decoded = await http_json.fetchJson(
        send: () => _httpClient.get(uri),
        timeout: timeout,
        onErrorResponse: (r) =>
            http.ClientException('Reverse geocoding HTTP ${r.statusCode}'),
      );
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

  void close() {
    if (_ownsHttpClient) _httpClient.close();
  }
}
