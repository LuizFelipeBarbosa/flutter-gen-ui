import 'dart:async';
import 'dart:convert';

import 'package:bayhop/places/place_result.dart';
import 'package:bayhop/util/async_cache.dart';
import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as json_util;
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

  Map<String, Object?> toJson() {
    return {
      'circle': {
        'center': {
          'latitude': latitude,
          'longitude': longitude,
        },
        'radius': radiusMeters,
      },
    };
  }
}

class PlacesException implements Exception {
  const PlacesException(this.message);

  final String message;

  @override
  String toString() => 'PlacesException: $message';
}

class GooglePlacesClient {
  GooglePlacesClient({
    http.Client? httpClient,
    this.apiKey = const String.fromEnvironment('GOOGLE_PLACES_API_KEY'),
    this.baseUrl = 'https://places.googleapis.com',
    this.fieldMask = defaultFieldMask,
    this.timeout = const Duration(seconds: 8),
    this.cacheDuration = const Duration(minutes: 10),
    DateTime Function()? now,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _now = now ?? DateTime.now;

  static const String defaultFieldMask =
      'places.id,'
      'places.displayName,'
      'places.formattedAddress,'
      'places.rating,'
      'places.userRatingCount,'
      'places.priceLevel,'
      'places.types,'
      'places.location,'
      'places.photos,'
      'places.googleMapsUri,'
      'places.websiteUri,'
      'places.nationalPhoneNumber,'
      'places.currentOpeningHours.openNow,'
      'places.regularOpeningHours.openNow,'
      'places.regularOpeningHours.weekdayDescriptions,'
      'places.accessibilityOptions';

  final http.Client _httpClient;
  final bool _ownsClient;
  final DateTime Function() _now;

  final String apiKey;
  final String baseUrl;
  final String fieldMask;
  final Duration timeout;
  final Duration cacheDuration;

  /// Search results keyed by request payload. Generated cards fire many
  /// identical lookups (several cards sharing one placeQuery, remounts on
  /// mode switches); the cache plus in-flight de-dup collapses them to one
  /// network request each.
  late final KeyedAsyncCache<List<PlaceResult>> _searchCache = KeyedAsyncCache(
    ttl: cacheDuration,
    maxEntries: 64,
    now: _now,
  );

  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    final trimmedQuery = query.trim();
    if (trimmedQuery.isEmpty) {
      throw const PlacesException('Text search query is required');
    }
    _validateMaxResultCount(maxResultCount);
    if (locationBias != null) _validateCircle(locationBias);

    final body = <String, Object?>{
      'textQuery': trimmedQuery,
      'maxResultCount': maxResultCount,
    };
    if (locationBias != null) body['locationBias'] = locationBias.toJson();
    final type = _nonEmpty(includedType);
    if (type != null) body['includedType'] = type;
    final language = _nonEmpty(languageCode);
    if (language != null) body['languageCode'] = language;
    final region = _nonEmpty(regionCode);
    if (region != null) body['regionCode'] = region;
    if (openNow != null) body['openNow'] = openNow;

    return _postSearch(
      path: 'places:searchText',
      body: body,
    );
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
    _validateMaxResultCount(maxResultCount);
    final circle = PlaceSearchCircle(
      latitude: latitude,
      longitude: longitude,
      radiusMeters: radiusMeters,
    );
    _validateCircle(circle);

    final body = <String, Object?>{
      'maxResultCount': maxResultCount,
      'locationRestriction': circle.toJson(),
    };
    final types = _nonEmptyList(includedTypes);
    if (types != null) body['includedTypes'] = types;
    final exclusions = _nonEmptyList(excludedTypes);
    if (exclusions != null) body['excludedTypes'] = exclusions;
    if (rankPreference != null) {
      body['rankPreference'] = _rankPreferenceValue(rankPreference);
    }
    final language = _nonEmpty(languageCode);
    if (language != null) body['languageCode'] = language;
    final region = _nonEmpty(regionCode);
    if (region != null) body['regionCode'] = region;

    return _postSearch(
      path: 'places:searchNearby',
      body: body,
    );
  }

  Uri? photoMediaUri(
    PlacePhoto photo, {
    int maxWidthPx = 480,
    int maxHeightPx = 320,
  }) {
    final key = _nonEmpty(apiKey);
    final name = _nonEmpty(photo.name);
    if (key == null || name == null) return null;

    final queryParameters = <String, String>{'key': key};
    if (maxWidthPx > 0) queryParameters['maxWidthPx'] = '$maxWidthPx';
    if (maxHeightPx > 0) queryParameters['maxHeightPx'] = '$maxHeightPx';

    return _uri('$name/media').replace(queryParameters: queryParameters);
  }

  void close() {
    if (_ownsClient) _httpClient.close();
  }

  Future<List<PlaceResult>> _postSearch({
    required String path,
    required Map<String, Object?> body,
  }) {
    // Body maps are built in deterministic insertion order, so the JSON
    // encoding is a stable cache key.
    return _searchCache.fetch(
      '$path|${jsonEncode(body)}',
      () => _postSearchUncached(path: path, body: body),
    );
  }

  Future<List<PlaceResult>> _postSearchUncached({
    required String path,
    required Map<String, Object?> body,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      throw const PlacesException(
        'GOOGLE_PLACES_API_KEY is required for Google Places requests',
      );
    }
    if (fieldMask.trim().isEmpty) {
      throw const PlacesException('Google Places field mask is required');
    }

    try {
      final decoded = await http_json.fetchJson(
        send: () => _httpClient.post(
          _uri(path),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': key,
            'X-Goog-FieldMask': fieldMask,
          },
          body: jsonEncode(body),
        ),
        timeout: timeout,
        onErrorResponse: (response) => PlacesException(_errorMessage(response)),
      );
      final places = json_util.strictMapList(json_util.map(decoded)['places']);
      // Unmodifiable: the same list instance is handed to every cache hit.
      return List<PlaceResult>.unmodifiable([
        for (final place in places) PlaceResult.fromJson(place),
      ]);
    } on PlacesException {
      rethrow;
    } on TimeoutException {
      throw const PlacesException('Google Places request timed out');
    } on FormatException {
      throw const PlacesException('Google Places returned invalid JSON');
    } on Object catch (error) {
      throw PlacesException('Google Places request failed: $error');
    }
  }

  Uri _uri(String path) => http_json.resolveApiPath(baseUrl, '/v1/$path');
}

void _validateMaxResultCount(int value) {
  if (value < 1 || value > 20) {
    throw const PlacesException(
      'Google Places maxResultCount must be between 1 and 20',
    );
  }
}

void _validateCircle(PlaceSearchCircle circle) {
  if (circle.latitude < -90 || circle.latitude > 90) {
    throw const PlacesException('Latitude must be between -90 and 90');
  }
  if (circle.longitude < -180 || circle.longitude > 180) {
    throw const PlacesException('Longitude must be between -180 and 180');
  }
  if (circle.radiusMeters <= 0 || circle.radiusMeters > 50000) {
    throw const PlacesException(
      'Google Places radius must be greater than 0 and no more than 50000',
    );
  }
}

String _rankPreferenceValue(NearbyRankPreference rankPreference) {
  return switch (rankPreference) {
    NearbyRankPreference.popularity => 'POPULARITY',
    NearbyRankPreference.distance => 'DISTANCE',
  };
}

String? _nonEmpty(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

List<String>? _nonEmptyList(List<String> values) {
  final trimmed = <String>[];
  for (final value in values) {
    final text = _nonEmpty(value);
    if (text != null) trimmed.add(text);
  }
  return trimmed.isEmpty ? null : trimmed;
}

String _errorMessage(http.Response response) {
  final body = http_json.responseBody(response);
  if (body.isEmpty) {
    return 'Google Places HTTP ${response.statusCode}';
  }

  try {
    final data = json_util.map(jsonDecode(body));
    final error = json_util.map(data['error']);
    final message =
        json_util.nullableTrimmedString(error['message']) ??
        json_util.nullableTrimmedString(data['message']);
    if (message != null) return message;
  } on FormatException {
    return 'Google Places HTTP ${response.statusCode}';
  }

  return 'Google Places HTTP ${response.statusCode}';
}
