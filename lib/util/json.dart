typedef JsonObject = Map<String, Object?>;

JsonObject map(Object? value) =>
    value is Map ? value.map((k, v) => MapEntry(k.toString(), v)) : const {};

List<JsonObject> mapList(Object? value) =>
    value is Map ? [map(value)] : strictMapList(value);

List<JsonObject> strictMapList(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) map(item),
      ]
    : const [];

String? nullableString(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

String string(Object? value, [String fallback = '']) =>
    nullableString(value) ?? fallback;

String? nullableTrimmedString(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

String trimmedString(Object? value, [String fallback = '']) =>
    nullableTrimmedString(value) ?? fallback;

int? strictNullableInteger(Object? value) => switch (value) {
  final int i => i,
  final double d when d.isFinite => d.round(),
  final String s => int.tryParse(s),
  _ => null,
};

int integer(Object? value, {int fallback = 0}) =>
    strictNullableInteger(value) ?? fallback;

int? nullableInteger(Object? value) => strictNullableInteger(value);

double? nullableDouble(Object? value) => switch (value) {
  final double d => d,
  final int i => i.toDouble(),
  final String s => double.tryParse(s),
  _ => null,
};

bool? nullableBoolean(Object? value) => switch (value) {
  final bool b => b,
  final String s => switch (s.toLowerCase()) {
    'true' => true,
    'false' => false,
    _ => null,
  },
  _ => null,
};

bool boolean(Object? value, {required bool fallback}) =>
    nullableBoolean(value) ?? fallback;

List<String> stringList(Object? value) => value is List
    ? [for (final item in value) ?nullableString(item)]
    : const [];

List<String> trimmedStringList(Object? value) => value is List
    ? [for (final item in value) ?nullableTrimmedString(item)]
    : const [];

/// Formats a snake_case identifier like `art_gallery` -> `Art Gallery`.
String typeLabel(String type) => type
    .split('_')
    .where((word) => word.isNotEmpty)
    .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
    .join(' ');

String capitalize(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

String formatLocalDayTime(DateTime time) {
  final day = _weekdays[time.weekday - 1];
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '$day $hour:$minute';
}

String formatClock24(DateTime time) =>
    '${time.hour.toString().padLeft(2, '0')}:'
    '${time.minute.toString().padLeft(2, '0')}';

String formatDurationCompact(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
