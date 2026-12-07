import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
import 'package:http/http.dart' as http;

class WeatherException implements Exception {
  const WeatherException(this.message);
  final String message;

  @override
  String toString() => 'WeatherException: $message';
}

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.fetchedAt,
    this.temperatureC,
    this.weatherCode,
    this.timezone,
    this.utcOffsetSeconds,
  });

  final double? temperatureC;
  final int? weatherCode;
  final String? timezone;
  final int? utcOffsetSeconds;
  final DateTime fetchedAt;

  String? get weatherLabel {
    final code = weatherCode;
    if (code == null) return null;
    return switch (code) {
      0 => 'clear sky',
      1 || 2 => 'partly cloudy',
      3 => 'overcast',
      45 || 48 => 'fog',
      >= 51 && <= 57 => 'drizzle',
      >= 61 && <= 67 => 'rain',
      >= 71 && <= 77 => 'snow',
      80 || 81 || 82 => 'rain showers',
      85 || 86 => 'snow showers',
      >= 95 && <= 99 => 'thunderstorm',
      _ => null,
    };
  }

  String get promptLabel {
    final t = temperatureC;
    if (t == null) return 'unknown';
    final label = weatherLabel;
    return label == null ? '${t.round()}C' : '${t.round()}C $label';
  }
}

class OpenMeteoForecastClient
    extends http_json.JsonHttpClient<WeatherException> {
  OpenMeteoForecastClient({
    super.httpClient,
    this.baseUrl = 'https://api.open-meteo.com',
    super.timeout = const Duration(seconds: 8),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  final String baseUrl;

  @override
  WeatherException buildException(String message, {int? statusCode}) =>
      WeatherException(message);

  @override
  WeatherException errorForResponse(http.Response response) =>
      WeatherException('Open-Meteo HTTP ${response.statusCode}');

  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    final uri = http_json
        .resolveApiPath(baseUrl, '/v1/forecast')
        .replace(
          queryParameters: {
            'latitude': '$latitude',
            'longitude': '$longitude',
            'current': 'temperature_2m,weather_code',
            'timezone': 'auto',
          },
        );
    final decoded = await requestJson(
      () => httpClient.get(uri),
      timeoutMessage: 'Open-Meteo request timed out',
      formatMessage: 'Open-Meteo returned invalid JSON',
      networkPrefix: 'Open-Meteo request failed',
    );
    if (decoded is! Map) {
      throw const WeatherException('Open-Meteo returned an unexpected payload');
    }
    final data = json_util.map(decoded);
    final current = json_util.map(data['current']);
    final temp = json_util.nullableDouble(current['temperature_2m']);
    final code = json_util.strictNullableInteger(current['weather_code']);
    final tz = json_util.nullableTrimmedString(data['timezone']);
    final offset = json_util.strictNullableInteger(data['utc_offset_seconds']);
    if (temp == null && code == null && tz == null && offset == null) {
      throw const WeatherException('Open-Meteo returned an empty forecast');
    }
    return WeatherSnapshot(
      fetchedAt: _now(),
      temperatureC: temp,
      weatherCode: code,
      timezone: tz,
      utcOffsetSeconds: offset,
    );
  }
}
