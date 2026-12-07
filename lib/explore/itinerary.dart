import 'package:bayhop/places/places.dart';
import 'package:bayhop/util/json.dart';
import 'package:flutter/foundation.dart';

String? _s(Object? v) => nullableTrimmedString(v);
String? _pick(JsonObject m, List<String> keys) =>
    [for (final k in keys) ?_s(m[k])].firstOrNull;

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
    PlaceResult p, {
    required String localId,
    String? notes,
  }) => .new(
    localId: localId,
    placeId: p.id,
    title: p.displayName,
    address: p.formattedAddress,
    category: p.types.isEmpty ? null : typeLabel(p.types.first),
    latitude: p.latitude,
    longitude: p.longitude,
    googleMapsUri: p.googleMapsUri,
    notes: notes,
  );
  factory ItineraryStop.fromAction(JsonObject c, {required String localId}) =>
      _fromMap(c, localId, false);
  factory ItineraryStop.fromJson(JsonObject j) =>
      _fromMap(j, _pick(j, ['localId', 'id']) ?? '', true);
  static ItineraryStop _fromMap(JsonObject raw, String id, bool strict) {
    final m = !strict && raw['place'] is Map ? map(raw['place']) : raw;
    String? f(List<String> keys) => strict ? _s(m[keys.first]) : _pick(m, keys);
    final title = f(['title', 'displayName']) ?? (strict ? null : 'Stop');
    if (title == null || (strict && id.isEmpty)) {
      throw const FormatException('Itinerary stop requires localId and title');
    }
    return .new(
      localId: id,
      placeId: f(['placeId', 'id']),
      title: title,
      address: f(['address', 'formattedAddress', 'placeQuery']),
      category: _s(m['category']),
      durationMinutes: integer(m['durationMinutes'], fallback: 60),
      latitude: nullableDouble(m['latitude']),
      longitude: nullableDouble(m['longitude']),
      googleMapsUri: _uri(m['googleMapsUri']),
      notes: _s(m['notes']),
    );
  }

  static ItineraryStop? tryFromJson(Object? v) {
    try {
      return v is Map ? .fromJson(map(v)) : null;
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

  String get dedupeKey => switch (placeId?.trim().toLowerCase()) {
    final id? when id.isNotEmpty => 'place:$id',
    _ => 'text:${_norm(title)}${address == null ? '' : '|${_norm(address!)}'}',
  };
  JsonObject toActionContext() => {
    'placeId': ?placeId,
    'title': title,
    'address': ?address,
    'category': ?category,
    'durationMinutes': durationMinutes,
    'latitude': ?latitude,
    'longitude': ?longitude,
    'googleMapsUri': ?googleMapsUri?.toString(),
    'notes': ?notes,
  };
  JsonObject toJson() => {'localId': localId, ...toActionContext()};
  String _row(int i, List<String> p) => '$i. ${p.join(' | ')}';
  String toPromptRow(int i) =>
      _row(i, [title, ?category, ?address, '$durationMinutes min visit time']);
  String toTransitPromptRow(int i) => _row(i, [
    title,
    ?address,
    ?category,
    '$durationMinutes min visit time',
    if ((latitude, longitude) case (final a?, final b?))
      'coords ${a.toStringAsFixed(5)},${b.toStringAsFixed(5)}',
  ]);
}

class ItineraryController extends ValueNotifier<List<ItineraryStop>> {
  ItineraryController() : super(const []);
  int _nextId = 1;

  bool addStop(ItineraryStop stop) => insertStop(value.length, stop);
  bool addPlace(PlaceResult p) => addStop(.fromPlace(p, localId: _id()));
  bool addFromAction(JsonObject c) => addStop(.fromAction(c, localId: _id()));
  void remove(String localId) => removeStop(localId);
  void clear() => value = const [];
  String? localIdForTitle(String t) => itineraryLocalIdForTitle(value, t);
  bool containsActionContext(JsonObject c) =>
      _hasKey(ItineraryStop.fromAction(c, localId: 'probe').dedupeKey);
  void move(String localId, int delta) {
    if (_idx(localId) case final i when i >= 0) reorder(i, i + delta);
  }

  ItineraryAddResult addFromActions(Iterable<JsonObject> contexts) {
    final keys = {for (final s in value) s.dedupeKey};
    final added = <ItineraryStop>[];
    var total = 0;
    for (final c in contexts) {
      total++;
      final s = ItineraryStop.fromAction(c, localId: _id());
      if (keys.add(s.dedupeKey)) added.add(s);
    }
    if (added.isNotEmpty) _set([...value, ...added]);
    return .new(added: added.length, skipped: total - added.length);
  }

  void replaceAll(Iterable<ItineraryStop> stops) {
    final unique = _dedupe(stops, (s) => s.dedupeKey);
    _nextId = _nextLocalIdAfter(unique);
    _set(unique);
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= value.length) return;
    final target = newIndex.clamp(0, value.length - 1);
    if (target == oldIndex) return;
    final next = [...value];
    _set(next..insert(target, next.removeAt(oldIndex)));
  }

  (ItineraryStop stop, int index)? removeStop(String localId) {
    final i = _idx(localId);
    if (i < 0) return null;
    final removed = value[i];
    _set([...value]..removeAt(i));
    return (removed, i);
  }

  bool insertStop(int index, ItineraryStop stop) {
    if (_hasKey(stop.dedupeKey)) return false;
    _set([...value]..insert(index.clamp(0, value.length), stop));
    return true;
  }

  String toPromptContext() => value.isEmpty
      ? 'Itinerary: empty. Avoid assuming saved stops.'
      : 'Itinerary: ${_rows((s, i) => s.toPromptRow(i))}. '
            'Avoid duplicate stops.';
  String toTransitPromptContext() => value.isEmpty
      ? 'Saved itinerary: empty. Do not route saved stops unless the '
            'user provides destinations.'
      : 'Saved itinerary stops in order: '
            '${_rows((s, i) => s.toTransitPromptRow(i))}. When the '
            'user asks to route the saved itinerary, preserve this order, use '
            'saved coordinates as routing and map context, and use '
            'TransitPlaceSearch for Google Places POIs so coordinate-bearing '
            'results can appear as Google Map markers.';
  void _set(List<ItineraryStop> next) => value = .unmodifiable(next);
  int _idx(String id) => value.indexWhere((s) => s.localId == id);
  bool _hasKey(String k) => value.any((s) => s.dedupeKey == k);
  String _rows(String Function(ItineraryStop, int) fmt) =>
      [for (var i = 0; i < value.length; i++) fmt(value[i], i + 1)].join('; ');
  String _id() => 'stop-${_nextId++}';
}

class ItineraryAddResult {
  const ItineraryAddResult({required this.added, required this.skipped});
  final int added;
  final int skipped;
  int get total => added + skipped;
}

class ItineraryEditOperation {
  const ItineraryEditOperation({
    required this.op,
    required this.targetTitle,
    this.newIndex,
    this.replacement,
  });
  factory ItineraryEditOperation.fromJson(JsonObject j) => .new(
    op: trimmedString(j['op']).toLowerCase(),
    targetTitle: trimmedString(j['targetTitle']),
    newIndex: strictNullableInteger(j['newIndex']),
    replacement: j['replacement'] is Map
        ? .fromJson(map(j['replacement']))
        : null,
  );
  final String op;
  final String targetTitle;
  final int? newIndex;
  final ItineraryEditReplacement? replacement;
}

class ItineraryEditReplacement {
  const ItineraryEditReplacement({
    this.title,
    this.placeQuery,
    this.category,
    this.durationMinutes,
  });
  factory ItineraryEditReplacement.fromJson(JsonObject j) => .new(
    title: _s(j['title']),
    placeQuery: _s(j['placeQuery']),
    category: _s(j['category']),
    durationMinutes: strictNullableInteger(j['durationMinutes']),
  );
  final String? title;
  final String? placeQuery;
  final String? category;
  final int? durationMinutes;
  JsonObject toActionContext() => {
    'title': ?title,
    'placeQuery': ?placeQuery,
    'category': ?category,
    'durationMinutes': ?durationMinutes,
  };
}

class ItineraryEditApplyResult {
  const ItineraryEditApplyResult({
    required this.stops,
    required this.appliedCount,
    required this.totalCount,
    required this.removedOrReplacedLocalIds,
    required this.replacementLocalIds,
  });
  final List<ItineraryStop> stops;
  final int appliedCount;
  final int totalCount;
  final Set<String> removedOrReplacedLocalIds;
  final Set<String> replacementLocalIds;
}

List<ItineraryEditOperation> itineraryEditOperationsFromJson(Object? v) =>
    strictMapList(v).map(ItineraryEditOperation.fromJson).toList();
String? itineraryLocalIdForTitle(Iterable<ItineraryStop> stops, String title) =>
    switch (_norm(title)) {
      '' => null,
      final t => stops.where((s) => _norm(s.title) == t).firstOrNull?.localId,
    };
ItineraryEditApplyResult applyItineraryEditOperations(
  List<ItineraryStop> snapshot,
  Iterable<ItineraryEditOperation> operations,
) {
  final w = [for (final s in snapshot) (stop: s, orig: s.localId as String?)];
  var nextId = _nextLocalIdAfter(snapshot);
  final rem = <String>{};
  var total = 0;
  var applied = 0;
  for (final op in operations) {
    total++;
    final t = _norm(op.targetTitle);
    final i = t.isEmpty ? -1 : w.indexWhere((e) => _norm(e.stop.title) == t);
    if (i < 0) continue;
    switch ((op.op, op.newIndex, op.replacement)) {
      case ('move', final n?, _):
        final target = n.clamp(0, w.length - 1);
        if (target == i) continue;
        w.insert(target, w.removeAt(i));
      case ('remove', _, _):
        if (w.removeAt(i).orig case final o?) rem.add(o);
      case ('replace', _, final r?) when r.title != null:
        if (w[i].orig case final o?) rem.add(o);
        w[i] = (
          stop: .fromAction(r.toActionContext(), localId: 'stop-${nextId++}'),
          orig: null,
        );
      default:
        continue;
    }
    applied++;
  }
  final res = _dedupe(w, (e) => e.stop.dedupeKey);
  final reps = res.where((e) => e.orig == null).map((e) => e.stop.localId);
  return .new(
    stops: .unmodifiable(res.map((e) => e.stop)),
    appliedCount: applied,
    totalCount: total,
    removedOrReplacedLocalIds: .unmodifiable(rem),
    replacementLocalIds: .unmodifiable(reps),
  );
}

List<ItineraryStop> itineraryStopsFromJson(Object? v) =>
    v is List ? [for (final x in v) ?ItineraryStop.tryFromJson(x)] : const [];
List<T> _dedupe<T>(Iterable<T> xs, String Function(T) key) {
  final s = <String>{};
  return xs.where((x) => s.add(key(x))).toList();
}

int _nextLocalIdAfter(List<ItineraryStop> stops) =>
    stops.fold(0, (m, s) {
      final g = RegExp(r'^stop-(\d+)$').firstMatch(s.localId)?.group(1);
      final id = int.tryParse(g ?? '');
      return id != null && id > m ? id : m;
    }) +
    1;

String _norm(String v) =>
    v.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
Uri? _uri(Object? v) => _s(v) == null ? null : Uri.tryParse(_s(v)!);
