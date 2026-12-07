import 'dart:convert';

import 'package:bayhop/places/place_result.dart';
import 'package:bayhop/util/async_cache.dart';
import 'package:bayhop/util/http_json.dart';
import 'package:bayhop/util/json.dart';
import 'package:http/http.dart' as http;

enum NearbyRankPreference { popularity, distance }

class PlaceSearchCircle {
  const PlaceSearchCircle({
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
  });
  final double latitude;
  final double longitude;
  final double radiusMeters;
  JsonObject toJson() => {
    'circle': {
      'center': {'latitude': latitude, 'longitude': longitude},
      'radius': radiusMeters,
    },
  };
}

class PlacesException implements Exception {
  const PlacesException(this.message);
  final String message;
  @override
  String toString() => 'PlacesException: $message';
}

class GooglePlacesClient extends JsonHttpClient<PlacesException> {
  GooglePlacesClient({
    super.httpClient,
    this.apiKey = const String.fromEnvironment('GOOGLE_PLACES_API_KEY'),
    this.baseUrl = 'https://places.googleapis.com',
    this.fieldMask = defaultFieldMask,
    super.timeout = const Duration(seconds: 8),
    this.cacheDuration = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;
  static const String defaultFieldMask =
      'places.id,places.displayName,places.formattedAddress,places.rating,'
      'places.userRatingCount,places.priceLevel,places.types,places.location,'
      'places.photos,places.googleMapsUri,places.websiteUri,'
      'places.nationalPhoneNumber,places.currentOpeningHours.openNow,'
      'places.regularOpeningHours.openNow,'
      'places.regularOpeningHours.weekdayDescriptions,'
      'places.accessibilityOptions';
  final DateTime Function() _now;
  final String apiKey;
  final String baseUrl;
  final String fieldMask;
  final Duration cacheDuration;
  late final _cache = KeyedAsyncCache<List<PlaceResult>>(
    ttl: cacheDuration,
    maxEntries: 64,
    now: _now,
  );
  @override
  PlacesException buildException(String message, {int? statusCode}) =>
      .new(message);
  @override
  PlacesException errorForResponse(http.Response response) {
    final b = responseBody(response);
    if (b.isNotEmpty) {
      try {
        final d = map(jsonDecode(b));
        final m = _s(map(d['error'])['message']) ?? _s(d['message']);
        if (m != null) return .new(m);
      } on FormatException {
        // Fall through to HTTP status message.
      }
    }
    return .new('Google Places HTTP ${response.statusCode}');
  }

  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    final q = query.trim();
    _req(q.isNotEmpty, 'Text search query is required');
    _validate(maxResultCount, locationBias);
    return _post('places:searchText', {
      'textQuery': q,
      'maxResultCount': maxResultCount,
      if (locationBias != null) 'locationBias': locationBias.toJson(),
      'includedType': ?_s(includedType),
      'languageCode': ?_s(languageCode),
      'regionCode': ?_s(regionCode),
      'openNow': ?openNow,
    });
  }

  Future<List<PlaceResult>> searchNearby({
    required double latitude,
    required double longitude,
    required double radiusMeters,
    int maxResultCount = 10,
    List<String> includedTypes = const [],
    List<String> excludedTypes = const [],
    NearbyRankPreference? rankPreference,
    String? languageCode,
    String? regionCode,
  }) async {
    final c = PlaceSearchCircle(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
    );
    _validate(maxResultCount, c);
    return _post('places:searchNearby', {
      'maxResultCount': maxResultCount,
      'locationRestriction': c.toJson(),
      'includedTypes': ?_ne(includedTypes),
      'excludedTypes': ?_ne(excludedTypes),
      if (rankPreference != null)
        'rankPreference': rankPreference == .popularity
            ? 'POPULARITY'
            : 'DISTANCE',
      'languageCode': ?_s(languageCode),
      'regionCode': ?_s(regionCode),
    });
  }

  Uri? photoMediaUri(
    PlacePhoto photo, {
    int maxWidthPx = 480,
    int maxHeightPx = 320,
  }) => switch ((_s(apiKey), _s(photo.name))) {
    (final k?, final n?) => _uri('$n/media').replace(
      queryParameters: {
        'key': k,
        if (maxWidthPx > 0) 'maxWidthPx': '$maxWidthPx',
        if (maxHeightPx > 0) 'maxHeightPx': '$maxHeightPx',
      },
    ),
    _ => null,
  };
  Future<List<PlaceResult>> _post(String path, JsonObject body) => _cache.fetch(
    '$path|${jsonEncode(body)}',
    () async {
      final key = apiKey.trim();
      _req(
        key.isNotEmpty,
        'GOOGLE_PLACES_API_KEY is required for Google Places requests',
      );
      _req(fieldMask.trim().isNotEmpty, 'Google Places field mask is required');
      final data = await requestJson(
        () => httpClient.post(
          _uri(path),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': key,
            'X-Goog-FieldMask': fieldMask,
          },
          body: jsonEncode(body),
        ),
        timeoutMessage: 'Google Places request timed out',
        formatMessage: 'Google Places returned invalid JSON',
        networkPrefix: 'Google Places request failed',
      );
      return List<PlaceResult>.unmodifiable([
        for (final p in strictMapList(map(data)['places']))
          PlaceResult.fromJson(p),
      ]);
    },
  );
  Uri _uri(String path) => resolveApiPath(baseUrl, '/v1/$path');
}

String? _s(Object? v) => nullableTrimmedString(v);
List<String>? _ne(List<String> v) => switch (trimmedStringList(v)) {
  final l when l.isNotEmpty => l,
  _ => null,
};
void _req(bool ok, String m) {
  if (!ok) throw PlacesException(m);
}

void _rng(num v, num lo, num hi, String name) =>
    _req(v >= lo && v <= hi, '$name must be between $lo and $hi');
void _validate(int n, PlaceSearchCircle? c) {
  _rng(n, 1, 20, 'Google Places maxResultCount');
  if (c == null) return;
  _rng(c.latitude, -90, 90, 'Latitude');
  _rng(c.longitude, -180, 180, 'Longitude');
  _req(
    c.radiusMeters > 0 && c.radiusMeters <= 50000,
    'Google Places radius must be greater than 0 and no more than 50000',
  );
}
