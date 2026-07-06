typedef JsonObject = Map<String, Object?>;

JsonObject map(Object? value) {
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return const {};
}

List<JsonObject> mapList(Object? value) {
  if (value is Map) return [map(value)];
  if (value is! List) return const [];

  return [
    for (final item in value)
      if (item is Map) map(item),
  ];
}

/// Like [mapList], but a bare map is not wrapped into a single-element list.
List<JsonObject> strictMapList(Object? value) {
  if (value is! List) return const [];

  return [
    for (final item in value)
      if (item is Map) map(item),
  ];
}

String string(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString();
  return text.isEmpty ? fallback : text;
}

String? nullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

/// Like [string], but trims surrounding whitespace before the empty check.
String trimmedString(Object? value, [String fallback = '']) {
  if (value == null) return fallback;
  final text = value.toString().trim();
  return text.isEmpty ? fallback : text;
}

/// Like [nullableString], but trims surrounding whitespace before the
/// empty check.
String? nullableTrimmedString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

int integer(Object? value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? nullableInteger(Object? value) {
  if (value == null) return null;
  return integer(value);
}

/// Like [nullableInteger], but returns null (instead of 0) for strings that
/// fail to parse and for unsupported types.
int? strictNullableInteger(Object? value) {
  if (value is int) return value;
  if (value is double) return value.round();
  if (value is String) return int.tryParse(value);
  return null;
}

double? nullableDouble(Object? value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

bool boolean(Object? value, {required bool fallback}) {
  if (value is bool) return value;
  if (value is String) {
    return switch (value.toLowerCase()) {
      'true' => true,
      'false' => false,
      _ => fallback,
    };
  }
  return fallback;
}

/// Non-null strings from a JSON list, dropping null and empty entries.
List<String> stringList(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) ?nullableString(item)];
}

/// Like [stringList], but trims each entry before the empty check.
List<String> trimmedStringList(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) ?nullableTrimmedString(item)];
}

bool? nullableBoolean(Object? value) {
  if (value is bool) return value;
  if (value is String) {
    return switch (value.toLowerCase()) {
      'true' => true,
      'false' => false,
      _ => null,
    };
  }
  return null;
}
