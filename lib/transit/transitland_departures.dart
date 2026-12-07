import 'dart:math' as math;

import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/util/json.dart' as j;

class TransitlandStop {
  const TransitlandStop({
    required this.key,
    required this.name,
    this.lat,
    this.lng,
  });
  final String key;
  final String name;
  final double? lat;
  final double? lng;
}

class TransitlandBoard {
  const TransitlandBoard({
    required this.departures,
    this.stationName,
    this.agencyName,
  });
  final List<TransitDeparture> departures;
  final String? stationName;
  final String? agencyName;
}

List<TransitlandStop> parseTransitlandStops(Object? data) {
  final seen = <String>{};
  final stops = <TransitlandStop>[];
  for (final s in j.mapList(j.map(data)['stops'])) {
    final key = _s(s['onestop_id']) ?? _s(s['id']) ?? '';
    final loc = j.strictNullableInteger(s['location_type']) ?? 0;
    if (key.isEmpty || loc < 0 || loc > 1 || !seen.add(key)) continue;
    final c = j.map(s['geometry'])['coordinates'];
    final pt = c is List && c.length >= 2 ? c : null;
    final name = j.trimmedString(s['stop_name']);
    final lat = j.nullableDouble(pt?[1]);
    final lng = j.nullableDouble(pt?[0]);
    stops.add(TransitlandStop(key: key, name: name, lat: lat, lng: lng));
  }
  return stops;
}

List<TransitlandStop> selectTransitlandStops(
  List<TransitlandStop> stops, {
  String? stopName,
  bool requireNameMatch = false,
  int maxStops = 3,
}) {
  final g = selectTransitlandStopGroups(
    stops,
    stopName: stopName,
    requireNameMatch: requireNameMatch,
    maxGroups: 1,
    maxStopsPerGroup: maxStops,
  );
  return g.isEmpty ? const [] : g.first;
}

List<List<TransitlandStop>> selectTransitlandStopGroups(
  List<TransitlandStop> stops, {
  String? stopName,
  bool requireNameMatch = false,
  double? nearLat,
  double? nearLng,
  double? maxDistanceMeters,
  int maxGroups = 3,
  int maxStopsPerGroup = 3,
}) {
  var pool = stops;
  if (nearLat != null && nearLng != null) {
    final cos = math.cos(nearLat * math.pi / 180);
    double d(TransitlandStop s) {
      if (s.lat == null || s.lng == null) return double.maxFinite;
      final dx = (s.lng! - nearLng) * cos;
      return (s.lat! - nearLat) * (s.lat! - nearLat) + dx * dx;
    }

    if (maxDistanceMeters != null) {
      final b = maxDistanceMeters / 111320;
      pool = pool.where((s) => d(s) <= b * b).toList();
    }
    pool = [...pool]..sort((a, b) => d(a).compareTo(d(b)));
  }
  final q = _norm(stopName ?? '');
  if (q.isNotEmpty) {
    final ex = pool.where((s) => _norm(s.name) == q).toList();
    final m = ex.isNotEmpty
        ? ex
        : pool.where((s) => _part(_norm(s.name), q)).toList();
    if (m.isEmpty && requireNameMatch) return const [];
    if (m.isNotEmpty) pool = m;
  }
  final groups = <String, List<TransitlandStop>>{};
  for (final s in pool) {
    final n = _norm(s.name);
    (groups[n.isEmpty ? '#${s.key}' : n] ??= []).add(s);
  }
  return [
    for (final g in groups.values.take(maxGroups))
      g.take(maxStopsPerGroup).toList(),
  ];
}

TransitlandBoard parseTransitlandDepartureBoard(
  Object? data, {
  required DateTime fetchedAt,
  String? lineFilter,
}) {
  final deps = <TransitDeparture>[];
  final filter = _norm(lineFilter ?? '');
  String? st;
  String? ag;
  for (final stop in j.mapList(j.map(data)['stops'])) {
    st ??= _s(stop['stop_name']);
    for (final row in j.mapList(stop['departures'])) {
      final trip = j.map(row['trip']);
      final r = j.map(trip['route']);
      if (filter.isNotEmpty && !_hasLine(r, filter)) continue;
      final dep = j.map(row['departure']);
      final est = _ts(dep, 'estimated');
      final dt = est ?? _ts(dep, 'scheduled');
      if (dt == null) continue;
      final secs = dt.difference(fetchedAt).inSeconds;
      if (secs < -60) continue;
      final live = est != null;
      final longName = _s(r['route_long_name']);
      final op = _s(j.map(r['agency'])['agency_name']);
      ag ??= op;
      deps.add(
        TransitDeparture(
          line: transitlandLineIdFor(j.strictNullableInteger(r['route_type'])),
          destination: _s(trip['trip_headsign']) ?? longName ?? 'Transit',
          minutes: secs <= 0 ? 0 : (secs / 60).round(),
          live: live,
          lineLabel: _s(r['route_short_name']) ?? longName,
          operatorName: op,
          serviceTime: dt.toLocal(),
          serviceTimeKind: live ? 'EstimatedUtc' : 'ScheduledUtc',
          timeStatusLabel: live ? 'Expected' : 'Scheduled',
          lineColorHex: normalizeLineHexColor(_s(r['route_color'])),
        ),
      );
    }
  }
  return TransitlandBoard(departures: deps, stationName: st, agencyName: ag);
}

String transitlandLineIdFor(int? t) {
  if (t == null) return regionalTransitLineId;
  final h = t >= 100 ? t ~/ 100 : -1;
  if (t == 3 || t == 11 || h == 2 || h == 7 || h == 8) return regionalBusLineId;
  if (t == 4 || h == 10 || h == 12) return regionalFerryLineId;
  if (const {0, 1, 2, 5, 6, 7, 12}.contains(t)) return regionalRailLineId;
  if (const {1, 3, 4, 9, 13, 14}.contains(h)) return regionalRailLineId;
  return regionalTransitLineId;
}

final _zone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$');
DateTime? _ts(Map<String, Object?> d, String k) {
  final u = j.trimmedString(d['${k}_utc']);
  final l = j.trimmedString(d['${k}_local']);
  final p = DateTime.tryParse(u.isEmpty || _zone.hasMatch(u) ? u : '${u}Z');
  return (p ?? DateTime.tryParse(_zone.hasMatch(l) ? l : ''))?.toUtc();
}

bool _hasLine(Map<String, Object?> r, String f) =>
    _norm(j.string(r['route_short_name'])) == f ||
    _norm(j.string(r['route_long_name'])) == f ||
    _norm(j.string(r['route_id'])) == f;
bool _part(String n, String q) =>
    n.isNotEmpty && (n.contains(q) || q.contains(n));
String? _s(Object? v) => j.nullableTrimmedString(v);
String _norm(String v) => v.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
