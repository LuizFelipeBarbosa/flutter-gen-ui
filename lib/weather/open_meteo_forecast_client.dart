import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Error thrown when an Open-Meteo forecast request fails.
class WeatherException implements Exception {
  /// Creates a [WeatherException] with a human-readable [message].
  const WeatherException(this.message);

  /// Describes what went wrong.
  final String message;

  @override
  String toString() => 'WeatherException: $message';
}

/// A point-in-time snapshot of current weather conditions.
class WeatherSnapshot {
  /// Creates a [WeatherSnapshot].
  const WeatherSnapshot({
    required this.fetchedAt,
    this.temperatureC,
    this.weatherCode,
    this.timezone,
    this.utcOffsetSeconds,
  });

  /// Current temperature in degrees Celsius, when available.
  final double? temperatureC;

  /// WMO weather code describing current conditions, when available.
  final int? weatherCode;

  /// IANA timezone identifier for the requested location, when available.
  final String? timezone;

  /// UTC offset in seconds for the requested location, when available.
  final int? utcOffsetSeconds;

  /// When this snapshot was fetched.
  final DateTime fetchedAt;

  /// Short lowercase label describing [weatherCode], or null when the code
  /// is missing or unrecognized.
  String? get weatherLabel => _weatherLabel(weatherCode);

  /// A compact label combining rounded temperature and [weatherLabel], e.g.
  /// `18C rain`, or `'unknown'` when temperature is unavailable.
  String get promptLabel {
    final temperature = temperatureC;
    if (temperature == null) return 'unknown';

    final label = weatherLabel;
    final rounded = temperature.round();
    return label == null ? '${rounded}C' : '${rounded}C $label';
  }
}

/// Keyless client for the Open-Meteo current weather forecast API.
class OpenMeteoForecastClient {
  /// Creates an [OpenMeteoForecastClient].
  OpenMeteoForecastClient({
    http.Client? httpClient,
    this.baseUrl = 'https://api.open-meteo.com',
    this.timeout = const Duration(seconds: 8),
    DateTime Function()? now,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _now = now ?? DateTime.now;

  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final DateTime Function() _now;

  /// Base URL for the Open-Meteo forecast API.
  final String baseUrl;

  /// Timeout applied to each forecast request.
  final Duration timeout;

  /// Fetches the current weather snapshot for [latitude]/[longitude].
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    final uri = _uri('/v1/forecast').replace(
      queryParameters: {
        'latitude': '$latitude',
        'longitude': '$longitude',
        'current': 'temperature_2m,weather_code',
        'timezone': 'auto',
      },
    );

    try {
      final response = await _httpClient.get(uri).timeout(timeout);

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw WeatherException(
          'Open-Meteo HTTP ${response.statusCode}',
        );
      }

      final decoded = jsonDecode(_responseBody(response));
      final data = _map(decoded);
      final current = _map(data['current']);

      return WeatherSnapshot(
        fetchedAt: _now(),
        temperatureC: _nullableDouble(current['temperature_2m']),
        weatherCode: _nullableInt(current['weather_code']),
        timezone: _nullableString(data['timezone']),
        utcOffsetSeconds: _nullableInt(data['utc_offset_seconds']),
      );
    } on WeatherException {
      rethrow;
    } on TimeoutException {
      throw const WeatherException('Open-Meteo request timed out');
    } on FormatException {
      throw const WeatherException('Open-Meteo returned invalid JSON');
    } on Object catch (error) {
      throw WeatherException('Open-Meteo request failed: $error');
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

String? _weatherLabel(int? code) {
  if (code == null) return null;

  return switch (code) {
    0 => 'clear sky',
    1 || 2 => 'partly cloudy',
    3 => 'overcast',
    45 || 48 => 'fog',
    51 || 52 || 53 || 54 || 55 || 56 || 57 => 'drizzle',
    61 || 62 || 63 || 64 || 65 || 66 || 67 => 'rain',
    71 || 72 || 73 || 74 || 75 || 76 || 77 => 'snow',
    80 || 81 || 82 => 'rain showers',
    85 || 86 => 'snow showers',
    95 || 96 || 97 || 98 || 99 => 'thunderstorm',
    _ => null,
  };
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
