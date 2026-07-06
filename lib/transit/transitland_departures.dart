import 'dart:math' as math;

import 'package:bayhop/transit/_json.dart' as json_util;
import 'package:bayhop/transit/bart_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';

/// Pure parsing/selection helpers for the Transitland v2 REST API, kept free
/// of HTTP so they are unit-testable with canned JSON.

class TransitlandStop {
  const TransitlandStop({
    required this.key,
    required this.name,
    this.lat,
    this.lng,
  });

  /// Onestop id when present, else the numeric record id — either works as
  /// the `{stop_key}` path segment of the departures endpoint.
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

  final List<BartDeparture> departures;
  final String? stationName;
  final String? agencyName;
}

List<TransitlandStop> parseTransitlandStops(Object? data) {
  // The same onestop id can appear repeatedly (one record per feed
  // version); one departures query covers them all.
  final seenKeys = <String>{};
  return [
    for (final stop in json_util.mapList(json_util.map(data)['stops']))
      if (_stopKey(stop).isNotEmpty &&
          _isBoardableStop(stop) &&
          seenKeys.add(_stopKey(stop)))
        TransitlandStop(
          key: _stopKey(stop),
          name: json_util.string(stop['stop_name']).trim(),
          lat: _stopCoordinate(stop, index: 1),
          lng: _stopCoordinate(stop, index: 0),
        ),
  ];
}

/// GTFS location_type 0 (stop/platform) or 1 (station) — entrances, generic
/// nodes, and boarding areas never carry departures.
bool _isBoardableStop(Map<String, Object?> stop) {
  final locationType = json_util.nullableInteger(stop['location_type']);
  return locationType == null || locationType == 0 || locationType == 1;
}

double? _stopCoordinate(Map<String, Object?> stop, {required int index}) {
  final coordinates = json_util.map(stop['geometry'])['coordinates'];
  if (coordinates is! List || coordinates.length < 2) return null;
  return json_util.nullableDouble(coordinates[index]);
}

/// Picks the stops worth querying for departures: the best name match when
/// [stopName] is given, then every stop sharing that name (platform children
/// of one station), capped at [maxStops].
///
/// With [requireNameMatch], an unmatched [stopName] yields an empty list so
/// the caller can fall back to a wider search instead of showing a random
/// nearby stop.
List<TransitlandStop> selectTransitlandStops(
  List<TransitlandStop> stops, {
  String? stopName,
  bool requireNameMatch = false,
  int maxStops = 3,
}) {
  final groups = selectTransitlandStopGroups(
    stops,
    stopName: stopName,
    requireNameMatch: requireNameMatch,
    maxGroups: 1,
    maxStopsPerGroup: maxStops,
  );
  return groups.isEmpty ? const [] : groups.first;
}

/// Ordered candidate stop groups, each a same-named cluster of platform
/// children. With [stopName], only matching groups survive (exact matches
/// outrank partial ones). With [nearLat]/[nearLng], groups come
/// nearest-first — the Transitland radius search returns stops in feed
/// order, not by distance — so a caller can fall through to the next
/// station when one has no departures (e.g. a ferry pier outside service
/// hours).
List<List<TransitlandStop>> selectTransitlandStopGroups(
  List<TransitlandStop> stops, {
  String? stopName,
  bool requireNameMatch = false,
  double? nearLat,
  double? nearLng,
  int maxGroups = 3,
  int maxStopsPerGroup = 3,
}) {
  if (stops.isEmpty) return const [];

  final needle = _normalize(stopName ?? '');
  var pool = stops;
  if (needle.isNotEmpty) {
    final exact = [
      for (final stop in stops)
        if (_normalize(stop.name) == needle) stop,
    ];
    final partial = [
      for (final stop in stops)
        if (_normalize(stop.name).contains(needle) ||
            needle.contains(_normalize(stop.name)))
          stop,
    ];
    if (exact.isNotEmpty) {
      pool = exact;
    } else if (partial.isNotEmpty) {
      pool = partial;
    } else if (requireNameMatch) {
      return const [];
    }
  }

  if (nearLat != null && nearLng != null) {
    double distanceSq(TransitlandStop stop) {
      final lat = stop.lat;
      final lng = stop.lng;
      if (lat == null || lng == null) return double.maxFinite;
      // Equirectangular approximation — plenty at neighborhood scale.
      final dLat = lat - nearLat;
      final dLng = (lng - nearLng) * math.cos(nearLat * math.pi / 180);
      return dLat * dLat + dLng * dLng;
    }

    pool = [...pool]
      ..sort((a, b) => distanceSq(a).compareTo(distanceSq(b)));
  }

  final groups = <String, List<TransitlandStop>>{};
  for (final stop in pool) {
    (groups[_normalize(stop.name)] ??= []).add(stop);
  }
  return [
    for (final group in groups.values.take(maxGroups))
      group.take(maxStopsPerGroup).toList(),
  ];
}

/// Parses one `GET /stops/{stop_key}/departures` response into departure
/// rows. Realtime estimates mark rows live; schedule-only rows are labeled
/// `Scheduled`. Rows already in the past are dropped.
TransitlandBoard parseTransitlandDepartureBoard(
  Object? data, {
  required DateTime fetchedAt,
  String? lineFilter,
}) {
  final departures = <BartDeparture>[];
  String? stationName;
  String? agencyName;

  for (final stop in json_util.mapList(json_util.map(data)['stops'])) {
    stationName ??= json_util.nullableString(
      json_util.string(stop['stop_name']).trim(),
    );
    for (final stopTime in json_util.mapList(stop['departures'])) {
      final trip = json_util.map(stopTime['trip']);
      final route = json_util.map(trip['route']);
      if (!_matchesTransitlandLineFilter(lineFilter, route)) continue;

      final serviceTime = _serviceTimeFor(stopTime, fetchedAt: fetchedAt);
      if (serviceTime == null) continue;
      final minutes = _minutesUntil(serviceTime.time, fetchedAt);
      if (minutes == null) continue;

      final shortName = json_util.string(route['route_short_name']).trim();
      final longName = json_util.string(route['route_long_name']).trim();
      final routeAgency = json_util
          .string(json_util.map(route['agency'])['agency_name'])
          .trim();
      agencyName ??= routeAgency.isEmpty ? null : routeAgency;

      final headsign = json_util.string(trip['trip_headsign']).trim();
      final destination = headsign.isNotEmpty
          ? headsign
          : longName.isNotEmpty
          ? longName
          : 'Transit';

      departures.add(
        BartDeparture(
          line: transitlandLineIdFor(
            json_util.nullableInteger(route['route_type']),
          ),
          destination: destination,
          minutes: minutes,
          live: serviceTime.live,
          lineLabel: shortName.isNotEmpty
              ? shortName
              : longName.isEmpty
              ? null
              : longName,
          operatorName: routeAgency.isEmpty ? null : routeAgency,
          serviceTime: serviceTime.time,
          serviceTimeKind: serviceTime.kind,
          timeStatusLabel: serviceTime.live ? 'Expected' : 'Scheduled',
          lineColorHex: _validHex(json_util.string(route['route_color'])),
        ),
      );
    }
  }

  return TransitlandBoard(
    departures: departures,
    stationName: stationName,
    agencyName: agencyName,
  );
}

/// Maps a GTFS (basic or extended) `route_type` to a BayHop regional bucket.
String transitlandLineIdFor(int? routeType) {
  if (routeType == null) return regionalTransitLineId;
  if (routeType == 3 ||
      routeType == 11 ||
      (routeType >= 200 && routeType <= 299) ||
      (routeType >= 700 && routeType <= 899)) {
    return regionalBusLineId;
  }
  if (routeType == 4 ||
      (routeType >= 1000 && routeType <= 1099) ||
      (routeType >= 1200 && routeType <= 1299)) {
    return regionalFerryLineId;
  }
  if (routeType <= 2 ||
      routeType == 5 ||
      routeType == 6 ||
      routeType == 7 ||
      routeType == 12 ||
      (routeType >= 100 && routeType <= 199) ||
      (routeType >= 300 && routeType <= 499) ||
      (routeType >= 900 && routeType <= 999) ||
      (routeType >= 1300 && routeType <= 1499)) {
    return regionalRailLineId;
  }
  return regionalTransitLineId;
}

class _TransitlandServiceTime {
  const _TransitlandServiceTime({
    required this.time,
    required this.live,
    required this.kind,
  });

  final DateTime time;
  final bool live;
  final String kind;
}

_TransitlandServiceTime? _serviceTimeFor(
  Map<String, Object?> stopTime, {
  required DateTime fetchedAt,
}) {
  final departure = json_util.map(stopTime['departure']);

  // Stored as local instants so the ETA clock renders in the viewer's zone.
  final estimated = _utcDateTime(departure['estimated_utc']);
  if (estimated != null) {
    return _TransitlandServiceTime(
      time: estimated.toLocal(),
      live: true,
      kind: 'EstimatedUtc',
    );
  }

  final scheduledUtc = _utcDateTime(departure['scheduled_utc']);
  if (scheduledUtc != null) {
    return _TransitlandServiceTime(
      time: scheduledUtc.toLocal(),
      live: false,
      kind: 'ScheduledUtc',
    );
  }

  // Schedule-only feeds without UTC stamps: combine the service date with
  // the GTFS clock time, read in the device's zone. Correct when the user is
  // near the stop, which is the dominant case for a departures board.
  final local = _localServiceTime(
    json_util.string(stopTime['service_date']),
    json_util.string(stopTime['departure_time']),
    fetchedAt: fetchedAt,
  );
  if (local == null) return null;
  return _TransitlandServiceTime(
    time: local,
    live: false,
    kind: 'ScheduledLocal',
  );
}

DateTime? _utcDateTime(Object? value) {
  final text = json_util.string(value).trim();
  if (text.isEmpty) return null;
  final parsed = DateTime.tryParse(text);
  if (parsed == null) return null;
  return parsed.isUtc ? parsed : DateTime.utc(
    parsed.year,
    parsed.month,
    parsed.day,
    parsed.hour,
    parsed.minute,
    parsed.second,
  );
}

DateTime? _localServiceTime(
  String serviceDate,
  String departureTime, {
  required DateTime fetchedAt,
}) {
  final clock = RegExp(
    r'^(\d{1,2}):(\d{2})(?::(\d{2}))?$',
  ).firstMatch(departureTime.trim());
  if (clock == null) return null;

  final hour = int.parse(clock.group(1)!);
  final minute = int.parse(clock.group(2)!);
  final second = int.tryParse(clock.group(3) ?? '') ?? 0;

  var date = DateTime.tryParse(serviceDate.trim());
  date ??= DateTime(fetchedAt.year, fetchedAt.month, fetchedAt.day);

  // GTFS clock times roll past midnight (e.g. 25:10 = 1:10am next day).
  return DateTime(
    date.year,
    date.month,
    date.day + hour ~/ 24,
    hour % 24,
    minute,
    second,
  );
}

int? _minutesUntil(DateTime serviceTime, DateTime fetchedAt) {
  final seconds = serviceTime.difference(fetchedAt).inSeconds;
  if (seconds < -60) return null;
  if (seconds <= 0) return 0;
  return (seconds / 60).round();
}

bool _matchesTransitlandLineFilter(
  String? lineFilter,
  Map<String, Object?> route,
) {
  final filter = _normalize(lineFilter ?? '');
  if (filter.isEmpty) return true;
  return [
    json_util.string(route['route_short_name']),
    json_util.string(route['route_long_name']),
    json_util.string(route['route_id']),
  ].any((value) => _normalize(value) == filter);
}

String? _validHex(String value) {
  var text = value.trim();
  if (text.startsWith('#')) text = text.substring(1);
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(text)) return null;
  return text.toUpperCase();
}

String _stopKey(Map<String, Object?> stop) {
  final onestopId = json_util.string(stop['onestop_id']).trim();
  if (onestopId.isNotEmpty) return onestopId;
  final id = json_util.nullableInteger(stop['id']);
  return id == null ? '' : id.toString();
}

String _normalize(String value) {
  return value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
}
