import 'package:bayhop/util/json.dart';

class PlaceResult {
  const PlaceResult({
    required this.id,
    required this.displayName,
    this.formattedAddress,
    this.rating,
    this.userRatingCount,
    this.priceLevel,
    this.googleMapsUri,
    this.websiteUri,
    this.phoneNumber,
    this.openNow,
    this.latitude,
    this.longitude,
    this.types = const [],
    this.photos = const [],
    this.weekdayDescriptions = const [],
    this.wheelchairAccessibleEntrance,
  });
  factory PlaceResult.fromJson(JsonObject j) => PlaceResult(
    id: _id(j),
    displayName:
        _s(_f(j, 'displayName', 'text')) ??
        (j['displayName'] is String ? _s(j['displayName']) : null) ??
        'Place',
    formattedAddress: _s(j['formattedAddress']),
    rating: _d(j['rating']),
    userRatingCount: strictNullableInteger(j['userRatingCount']),
    priceLevel: _s(j['priceLevel']),
    googleMapsUri: _u(j['googleMapsUri']),
    websiteUri: _u(j['websiteUri']),
    phoneNumber: _s(j['nationalPhoneNumber']) ?? _s(j['phoneNumber']),
    openNow:
        _b(_f(j, 'currentOpeningHours', 'openNow')) ??
        _b(_f(j, 'regularOpeningHours', 'openNow')) ??
        _b(j['openNow']),
    latitude: _d(_f(j, 'location', 'latitude')) ?? _d(j['latitude']),
    longitude: _d(_f(j, 'location', 'longitude')) ?? _d(j['longitude']),
    types: trimmedStringList(j['types']),
    photos: [
      for (final p in strictMapList(j['photos']))
        if (_s(p['name']) != null) .fromJson(p),
    ],
    weekdayDescriptions: trimmedStringList(
      _f(j, 'regularOpeningHours', 'weekdayDescriptions'),
    ),
    wheelchairAccessibleEntrance: _b(
      _f(j, 'accessibilityOptions', 'wheelchairAccessibleEntrance'),
    ),
  );
  final String id;
  final String displayName;
  final String? formattedAddress;
  final double? rating;
  final int? userRatingCount;
  final String? priceLevel;
  final Uri? googleMapsUri;
  final Uri? websiteUri;
  final String? phoneNumber;
  final bool? openNow;
  final double? latitude;
  final double? longitude;
  final List<String> types;
  final List<PlacePhoto> photos;
  final List<String> weekdayDescriptions;
  final bool? wheelchairAccessibleEntrance;
  PlacePhoto? get primaryPhoto => photos.isEmpty ? null : photos.first;
  String? get ratingLabel => rating == null
      ? null
      : '${rating!.toStringAsFixed(1)}'
            '${(userRatingCount ?? 0) > 0 ? ' ($userRatingCount)' : ''}';
  String? get priceLabel => switch (priceLevel?.toUpperCase()) {
    'PRICE_LEVEL_FREE' => 'Free',
    'PRICE_LEVEL_INEXPENSIVE' => r'$',
    'PRICE_LEVEL_MODERATE' => r'$$',
    'PRICE_LEVEL_EXPENSIVE' => r'$$$',
    'PRICE_LEVEL_VERY_EXPENSIVE' => r'$$$$',
    _ => null,
  };
  String? get openLabel =>
      openNow == null ? null : (openNow! ? 'Open now' : 'Closed now');
  List<String> get tags => types.take(3).map(typeLabel).toList();
  List<String> get metadata => [?ratingLabel, ?priceLabel, ?openLabel];
  JsonObject toJson() => {
    'id': id,
    'displayName': displayName,
    'formattedAddress': ?formattedAddress,
    'rating': ?rating,
    'userRatingCount': ?userRatingCount,
    'priceLevel': ?priceLevel,
    'googleMapsUri': ?googleMapsUri?.toString(),
    'websiteUri': ?websiteUri?.toString(),
    'phoneNumber': ?phoneNumber,
    'openNow': ?openNow,
    'latitude': ?latitude,
    'longitude': ?longitude,
    if (types.isNotEmpty) 'types': types,
    if (photos.isNotEmpty) 'photos': [for (final p in photos) p.toJson()],
    if (weekdayDescriptions.isNotEmpty)
      'regularOpeningHours': {'weekdayDescriptions': weekdayDescriptions},
    if (wheelchairAccessibleEntrance case final w?)
      'accessibilityOptions': {'wheelchairAccessibleEntrance': w},
  };
}

class PlacePhoto {
  const PlacePhoto({
    required this.name,
    this.widthPx,
    this.heightPx,
    this.authorAttributions = const [],
  });
  factory PlacePhoto.fromJson(JsonObject j) => .new(
    name: trimmedString(j['name']),
    widthPx: strictNullableInteger(j['widthPx']),
    heightPx: strictNullableInteger(j['heightPx']),
    authorAttributions: [
      for (final a in strictMapList(j['authorAttributions'])) .fromJson(a),
    ],
  );
  final String name;
  final int? widthPx;
  final int? heightPx;
  final List<PlacePhotoAttribution> authorAttributions;
  String? get attributionLabel =>
      [for (final a in authorAttributions) ?a.displayName].firstOrNull;
  JsonObject toJson() => {
    'name': name,
    'widthPx': ?widthPx,
    'heightPx': ?heightPx,
    if (authorAttributions.isNotEmpty)
      'authorAttributions': [for (final a in authorAttributions) a.toJson()],
  };
}

class PlacePhotoAttribution {
  const PlacePhotoAttribution({this.displayName, this.uri, this.photoUri});
  factory PlacePhotoAttribution.fromJson(JsonObject j) => .new(
    displayName: _s(j['displayName']),
    uri: _u(j['uri']),
    photoUri: _u(j['photoUri']),
  );
  final String? displayName;
  final Uri? uri;
  final Uri? photoUri;
  JsonObject toJson() => {
    'displayName': ?displayName,
    'uri': ?uri?.toString(),
    'photoUri': ?photoUri?.toString(),
  };
}

String? _s(Object? v) => nullableTrimmedString(v);
bool? _b(Object? v) => nullableBoolean(v);
double? _d(Object? v) => nullableDouble(v);
Object? _f(JsonObject j, String a, String b) => map(j[a])[b];
Uri? _u(Object? v) => _s(v) == null ? null : Uri.tryParse(_s(v)!);
String _id(JsonObject j) {
  final n = _s(j['name']);
  return _s(j['id']) ??
      (n != null && n.startsWith('places/') ? n.substring(7) : n) ??
      _s(_f(j, 'displayName', 'text')) ??
      (j['displayName'] is String ? _s(j['displayName']) : null) ??
      'place';
}
