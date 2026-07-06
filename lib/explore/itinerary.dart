import 'package:bayhop/places/places.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/foundation.dart';

class ItineraryStop {
  const ItineraryStop({
    required this.localId,
    required this.title,
    this.placeId,
    this.address,
    this.category,
    this.durationMinutes = 60,
    this.latitude,
    this.longitude,
    this.googleMapsUri,
    this.notes,
  });

  factory ItineraryStop.fromPlace(
    PlaceResult place, {
    required String localId,
    String? notes,
  }) {
    return ItineraryStop(
      localId: localId,
      placeId: place.id,
      title: place.displayName,
      address: place.formattedAddress,
      category: place.types.isEmpty ? null : _typeLabel(place.types.first),
      latitude: place.latitude,
      longitude: place.longitude,
      googleMapsUri: place.googleMapsUri,
      notes: notes,
    );
  }

  factory ItineraryStop.fromAction(
    Map<String, Object?> context, {
    required String localId,
  }) {
    return ItineraryStop(
      localId: localId,
      placeId:
          json_util.nullableTrimmedString(context['placeId']) ??
          json_util.nullableTrimmedString(context['id']),
      title:
          json_util.nullableTrimmedString(context['title']) ??
          json_util.nullableTrimmedString(context['displayName']) ??
          'Stop',
      address:
          json_util.nullableTrimmedString(context['address']) ??
          json_util.nullableTrimmedString(context['formattedAddress']),
      category: json_util.nullableTrimmedString(context['category']),
      durationMinutes: json_util.integer(
        context['durationMinutes'],
        fallback: 60,
      ),
      latitude: json_util.nullableDouble(context['latitude']),
      longitude: json_util.nullableDouble(context['longitude']),
      googleMapsUri: _uri(context['googleMapsUri']),
      notes: json_util.nullableTrimmedString(context['notes']),
    );
  }

  factory ItineraryStop.fromJson(Map<String, Object?> json) {
    final localId =
        json_util.nullableTrimmedString(json['localId']) ??
        json_util.nullableTrimmedString(json['id']);
    final title = json_util.nullableTrimmedString(json['title']);
    if (localId == null || title == null) {
      throw const FormatException('Itinerary stop requires localId and title');
    }

    return ItineraryStop(
      localId: localId,
      placeId: json_util.nullableTrimmedString(json['placeId']),
      title: title,
      address: json_util.nullableTrimmedString(json['address']),
      category: json_util.nullableTrimmedString(json['category']),
      durationMinutes: json_util.integer(json['durationMinutes'], fallback: 60),
      latitude: json_util.nullableDouble(json['latitude']),
      longitude: json_util.nullableDouble(json['longitude']),
      googleMapsUri: _uri(json['googleMapsUri']),
      notes: json_util.nullableTrimmedString(json['notes']),
    );
  }

  static ItineraryStop? tryFromJson(Object? value) {
    if (value is! Map) return null;

    try {
      return ItineraryStop.fromJson(
        value.map((key, value) => MapEntry(key.toString(), value)),
      );
    } on FormatException {
      return null;
    }
  }

  final String localId;
  final String? placeId;
  final String title;
  final String? address;
  final String? category;
  final int durationMinutes;
  final double? latitude;
  final double? longitude;
  final Uri? googleMapsUri;
  final String? notes;

  String get dedupeKey {
    final id = placeId?.trim().toLowerCase();
    if (id != null && id.isNotEmpty) return 'place:$id';
    final addressPart = address == null ? '' : '|${_normalize(address!)}';
    return 'text:${_normalize(title)}$addressPart';
  }

  Map<String, Object?> toActionContext() {
    return {
      'placeId': placeId,
      'title': title,
      'address': address,
      'category': category,
      'durationMinutes': durationMinutes,
      'latitude': latitude,
      'longitude': longitude,
      'googleMapsUri': googleMapsUri?.toString(),
      'notes': notes,
    }..removeWhere((_, value) => value == null);
  }

  Map<String, Object?> toJson() {
    return {
      'localId': localId,
      'placeId': placeId,
      'title': title,
      'address': address,
      'category': category,
      'durationMinutes': durationMinutes,
      'latitude': latitude,
      'longitude': longitude,
      'googleMapsUri': googleMapsUri?.toString(),
      'notes': notes,
    }..removeWhere((_, value) => value == null);
  }

  String toPromptRow(int index) {
    final details = [
      title,
      ?category,
      ?address,
      '$durationMinutes min visit time',
    ].join(' | ');
    return '$index. $details';
  }

  String toTransitPromptRow(int index) {
    final coordinateLabel = latitude == null || longitude == null
        ? null
        : 'coords ${latitude!.toStringAsFixed(5)},'
              '${longitude!.toStringAsFixed(5)}';
    final details = [
      title,
      ?address,
      ?category,
      '$durationMinutes min visit time',
      ?coordinateLabel,
    ].join(' | ');
    return '$index. $details';
  }
}

class ItineraryController extends ValueNotifier<List<ItineraryStop>> {
  ItineraryController() : super(const []);

  int _nextId = 1;

  bool addStop(ItineraryStop stop) {
    final key = stop.dedupeKey;
    if (value.any((existing) => existing.dedupeKey == key)) return false;
    value = [...value, stop];
    return true;
  }

  bool addPlace(PlaceResult place) {
    return addStop(
      ItineraryStop.fromPlace(place, localId: _createLocalId()),
    );
  }

  bool addFromAction(Map<String, Object?> context) {
    return addStop(
      ItineraryStop.fromAction(context, localId: _createLocalId()),
    );
  }

  ItineraryAddResult addFromActions(Iterable<Map<String, Object?>> contexts) {
    var added = 0;
    var skipped = 0;
    final existingKeys = value.map((stop) => stop.dedupeKey).toSet();
    final nextStops = [...value];

    for (final context in contexts) {
      final stop = ItineraryStop.fromAction(
        context,
        localId: _createLocalId(),
      );
      if (!existingKeys.add(stop.dedupeKey)) {
        skipped++;
        continue;
      }

      nextStops.add(stop);
      added++;
    }

    if (added > 0) value = nextStops;
    return ItineraryAddResult(added: added, skipped: skipped);
  }

  void remove(String localId) {
    value = [
      for (final stop in value)
        if (stop.localId != localId) stop,
    ];
  }

  void clear() {
    value = const [];
  }

  void replaceAll(Iterable<ItineraryStop> stops) {
    final keys = <String>{};
    final uniqueStops = <ItineraryStop>[];
    for (final stop in stops) {
      if (keys.add(stop.dedupeKey)) uniqueStops.add(stop);
    }

    _nextId = _nextLocalIdAfter(uniqueStops);
    value = List.unmodifiable(uniqueStops);
  }

  void move(String localId, int delta) {
    final current = [...value];
    final index = current.indexWhere((stop) => stop.localId == localId);
    if (index < 0) return;
    final nextIndex = (index + delta).clamp(0, current.length - 1);
    if (nextIndex == index) return;

    final stop = current.removeAt(index);
    current.insert(nextIndex, stop);
    value = current;
  }

  /// Moves the stop at [oldIndex] to [newIndex].
  ///
  /// Both indexes refer to positions in the current list, matching
  /// `ReorderableListView.onReorderItem`'s adjusted-index convention.
  void reorder(int oldIndex, int newIndex) {
    final current = [...value];
    if (oldIndex < 0 || oldIndex >= current.length) return;

    final target = newIndex.clamp(0, current.length - 1);
    if (target == oldIndex) return;

    final stop = current.removeAt(oldIndex);
    current.insert(target, stop);
    value = current;
  }

  /// Removes the stop with [localId] and returns it with the index it held,
  /// so callers can offer an undo that restores it in place.
  (ItineraryStop stop, int index)? removeStop(String localId) {
    final index = value.indexWhere((stop) => stop.localId == localId);
    if (index < 0) return null;

    final current = [...value];
    final removed = current.removeAt(index);
    value = current;
    return (removed, index);
  }

  /// Restores [stop] at [index] (clamped to the list bounds).
  ///
  /// Returns false without changes when an equivalent stop already exists.
  bool insertStop(int index, ItineraryStop stop) {
    final key = stop.dedupeKey;
    if (value.any((existing) => existing.dedupeKey == key)) return false;

    final current = [...value]..insert(index.clamp(0, value.length), stop);
    value = current;
    return true;
  }

  /// Whether the place described by a card's action payload is already saved.
  bool containsActionContext(Map<String, Object?> context) {
    final key = ItineraryStop.fromAction(context, localId: 'probe').dedupeKey;
    return value.any((stop) => stop.dedupeKey == key);
  }

  String toPromptContext() {
    if (value.isEmpty) {
      return 'Itinerary: empty. Avoid assuming saved stops.';
    }

    final rows = <String>[];
    for (var i = 0; i < value.length; i++) {
      rows.add(value[i].toPromptRow(i + 1));
    }
    return 'Itinerary: ${rows.join('; ')}. Avoid duplicate stops.';
  }

  String toTransitPromptContext() {
    if (value.isEmpty) {
      return 'Saved itinerary: empty. Do not route saved stops unless the '
          'user provides destinations.';
    }

    final rows = <String>[];
    for (var i = 0; i < value.length; i++) {
      rows.add(value[i].toTransitPromptRow(i + 1));
    }
    return 'Saved itinerary stops in order: ${rows.join('; ')}. When the '
        'user asks to route the saved itinerary, preserve this order, use '
        'saved coordinates as routing and map context, and use '
        'TransitPlaceSearch for Google Places POIs so coordinate-bearing '
        'results can appear as Google Map markers.';
  }

  String _createLocalId() => 'stop-${_nextId++}';
}

class ItineraryAddResult {
  const ItineraryAddResult({
    required this.added,
    required this.skipped,
  });

  final int added;
  final int skipped;

  int get total => added + skipped;
}

List<ItineraryStop> itineraryStopsFromJson(Object? value) {
  if (value is! List) return const [];

  return [
    for (final item in value) ?ItineraryStop.tryFromJson(item),
  ];
}

int _nextLocalIdAfter(List<ItineraryStop> stops) {
  var maxId = 0;
  for (final stop in stops) {
    final match = RegExp(r'^stop-(\d+)$').firstMatch(stop.localId);
    if (match == null) continue;

    final id = int.tryParse(match.group(1) ?? '');
    if (id != null && id > maxId) maxId = id;
  }
  return maxId + 1;
}

String _normalize(String value) {
  return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}

String _typeLabel(String type) {
  final words = type
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
  return words.join(' ');
}

Uri? _uri(Object? value) {
  final text = json_util.nullableTrimmedString(value);
  if (text == null) return null;
  return Uri.tryParse(text);
}
