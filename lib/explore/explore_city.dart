import 'package:flutter/foundation.dart';

/// A city selected as the anchor for Explore mode, sourced from search,
/// reverse geocoding, or a saved default.
class SelectedCity {
  const SelectedCity({
    required this.name,
    required this.latitude,
    required this.longitude,
    this.admin1,
    this.country,
    this.countryCode,
    this.timezone,
    this.isApproximate = false,
  });

  /// Parses a [SelectedCity] from JSON.
  ///
  /// Throws a [FormatException] when `name`, `latitude`, or `longitude` is
  /// missing. Use [tryParse] for a null-safe alternative.
  factory SelectedCity.fromJson(Map<String, Object?> json) {
    final name = _string(json['name']);
    final latitude = _double(json['latitude']);
    final longitude = _double(json['longitude']);
    if (name == null || latitude == null || longitude == null) {
      throw const FormatException(
        'Selected city requires name, latitude, and longitude',
      );
    }

    return SelectedCity(
      name: name,
      latitude: latitude,
      longitude: longitude,
      admin1: _string(json['admin1']),
      country: _string(json['country']),
      countryCode: _string(json['countryCode']),
      timezone: _string(json['timezone']),
      isApproximate: json['isApproximate'] == true,
    );
  }

  /// Parses a [SelectedCity] from a decoded JSON value, returning null when
  /// [value] is not a map or is missing required fields.
  static SelectedCity? tryParse(Object? value) {
    if (value is! Map) return null;

    try {
      return SelectedCity.fromJson(
        value.map((key, value) => MapEntry(key.toString(), value)),
      );
    } on FormatException {
      return null;
    }
  }

  /// The city name, e.g. `Oakland`.
  final String name;

  /// The first-level administrative region, e.g. `California`.
  final String? admin1;

  /// The full country name, e.g. `United States`.
  final String? country;

  /// The ISO country code, e.g. `US`.
  final String? countryCode;

  /// Latitude in decimal degrees.
  final double latitude;

  /// Longitude in decimal degrees.
  final double longitude;

  /// The IANA timezone identifier, e.g. `America/Los_Angeles`.
  final String? timezone;

  /// Whether this city came from a reverse-geocode fallback (e.g. "Your
  /// area") rather than an explicit user selection.
  final bool isApproximate;

  /// A short label for display, e.g. `Oakland, US`.
  ///
  /// Prefers [countryCode], falling back to [country], then just [name].
  String get displayLabel {
    final region = countryCode ?? country;
    return region == null ? name : '$name, $region';
  }

  /// A single-sentence summary of this city for model prompts, e.g.
  /// `City: Oakland, US (37.80, -122.27, tz America/Los_Angeles).`
  String promptFacts() {
    final label = isApproximate ? 'approximate $displayLabel' : displayLabel;
    final coordinates =
        '${latitude.toStringAsFixed(2)}, ${longitude.toStringAsFixed(2)}';
    final tzClause = timezone == null ? '' : ', tz $timezone';
    return 'City: $label ($coordinates$tzClause).';
  }

  /// Serializes this city to JSON.
  Map<String, Object?> toJson() {
    return {
      'name': name,
      'admin1': admin1,
      'country': country,
      'countryCode': countryCode,
      'latitude': latitude,
      'longitude': longitude,
      'timezone': timezone,
      'isApproximate': isApproximate,
    }..removeWhere((_, value) => value == null);
  }
}

/// Holds the city currently selected for Explore mode.
class SelectedCityController extends ValueNotifier<SelectedCity?> {
  /// Creates a controller, optionally seeded with [value].
  SelectedCityController([super.value]);
}

String? _string(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

double? _double(Object? value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}
