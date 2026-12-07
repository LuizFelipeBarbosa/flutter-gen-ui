import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/foundation.dart';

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

  factory SelectedCity.fromJson(Map<String, Object?> json) {
    final name = json_util.nullableTrimmedString(json['name']);
    final lat = json_util.nullableDouble(json['latitude']);
    final lng = json_util.nullableDouble(json['longitude']);
    if (name == null || lat == null || lng == null) {
      throw const FormatException(
        'Selected city requires name, latitude, and longitude',
      );
    }
    return SelectedCity(
      name: name,
      latitude: lat,
      longitude: lng,
      admin1: json_util.nullableTrimmedString(json['admin1']),
      country: json_util.nullableTrimmedString(json['country']),
      countryCode: json_util.nullableTrimmedString(json['countryCode']),
      timezone: json_util.nullableTrimmedString(json['timezone']),
      isApproximate: json['isApproximate'] == true,
    );
  }

  static SelectedCity? tryParse(Object? value) {
    if (value is! Map) return null;
    try {
      return SelectedCity.fromJson(json_util.map(value));
    } on FormatException {
      return null;
    }
  }

  final String name;
  final String? admin1;
  final String? country;
  final String? countryCode;
  final double latitude;
  final double longitude;
  final String? timezone;
  final bool isApproximate;

  String get cityKey =>
      '$name|${latitude.toStringAsFixed(3)}|${longitude.toStringAsFixed(3)}';

  String get displayLabel {
    final region = countryCode ?? country;
    return region == null ? name : '$name, $region';
  }

  String promptFacts() {
    final label = isApproximate ? 'approximate $displayLabel' : displayLabel;
    final coords =
        '${latitude.toStringAsFixed(2)}, ${longitude.toStringAsFixed(2)}';
    final tz = timezone == null ? '' : ', tz $timezone';
    return 'City: $label ($coords$tz).';
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'admin1': ?admin1,
    'country': ?country,
    'countryCode': ?countryCode,
    'latitude': latitude,
    'longitude': longitude,
    'timezone': ?timezone,
    'isApproximate': isApproximate,
  };
}

class SelectedCityController extends ValueNotifier<SelectedCity?> {
  SelectedCityController([super.value]);
}
