import 'dart:math' as math;

import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:flutter/foundation.dart';

const Map<String, List<String>> watchableLineStations = {
  'bart-red': [
    'Richmond',
    'El Cerrito del Norte',
    'El Cerrito Plaza',
    'North Berkeley',
    'Downtown Berkeley',
    'Ashby',
    'MacArthur',
    '19th St Oakland',
    '12th St Oakland',
    'West Oakland',
    'Embarcadero',
    'Montgomery St',
    'Powell St',
    'Civic Center',
    '16th St Mission',
    '24th St Mission',
    'Glen Park',
    'Balboa Park',
    'Daly City',
    'Colma',
    'South San Francisco',
    'San Bruno',
    'SFO',
    'Millbrae',
  ],
  'bart-yellow': [
    'Antioch',
    'Pittsburg/Bay Point',
    'North Concord',
    'Concord',
    'Pleasant Hill',
    'Walnut Creek',
    'Lafayette',
    'Orinda',
    'Rockridge',
    'MacArthur',
    '19th St Oakland',
    '12th St Oakland',
    'West Oakland',
    'Embarcadero',
    'Montgomery St',
    'Powell St',
    'Civic Center',
    '16th St Mission',
    '24th St Mission',
    'Glen Park',
    'Balboa Park',
    'Daly City',
    'Colma',
    'South San Francisco',
    'San Bruno',
    'SFO',
    'Millbrae',
  ],
  'bart-orange': [
    'Richmond',
    'El Cerrito del Norte',
    'El Cerrito Plaza',
    'North Berkeley',
    'Downtown Berkeley',
    'Ashby',
    'MacArthur',
    '19th St Oakland',
    '12th St Oakland',
    'Lake Merritt',
    'Fruitvale',
    'Coliseum',
    'San Leandro',
    'Bay Fair',
    'Hayward',
    'South Hayward',
    'Union City',
    'Fremont',
    'Warm Springs',
    'Milpitas',
    'Berryessa/North San Jose',
  ],
  'bart-green': [
    'Berryessa/North San Jose',
    'Milpitas',
    'Warm Springs',
    'Fremont',
    'Union City',
    'South Hayward',
    'Hayward',
    'Bay Fair',
    'San Leandro',
    'Coliseum',
    'Fruitvale',
    'Lake Merritt',
    '12th St Oakland',
    '19th St Oakland',
    'West Oakland',
    'Embarcadero',
    'Montgomery St',
    'Powell St',
    'Civic Center',
    '16th St Mission',
    '24th St Mission',
    'Glen Park',
    'Balboa Park',
    'Daly City',
  ],
  'bart-blue': [
    'Dublin/Pleasanton',
    'West Dublin/Pleasanton',
    'Castro Valley',
    'Bay Fair',
    'San Leandro',
    'Coliseum',
    'Fruitvale',
    'Lake Merritt',
    '12th St Oakland',
    '19th St Oakland',
    'West Oakland',
    'Embarcadero',
    'Montgomery St',
    'Powell St',
    'Civic Center',
    '16th St Mission',
    '24th St Mission',
    'Glen Park',
    'Balboa Park',
    'Daly City',
  ],
  'caltrain': [
    'San Francisco',
    '22nd St',
    'Bayshore',
    'South SF',
    'San Bruno',
    'Millbrae',
    'Burlingame',
    'San Mateo',
    'Hillsdale',
    'Belmont',
    'San Carlos',
    'Redwood City',
    'Menlo Park',
    'Palo Alto',
    'California Ave',
    'Mountain View',
    'Sunnyvale',
    'Lawrence',
    'Santa Clara',
    'San Jose Diridon',
  ],
};

enum JourneyWatchSource { bart, caltrain511 }

@immutable
class JourneyWatchTarget {
  const JourneyWatchTarget({
    required this.source,
    required this.stationIdentifier,
    required this.lineId,
    required this.travelTowardListEnd,
    required this.toStationIndex,
    required this.expectedBoardTime,
    required this.lineLabel,
    required this.stationName,
    required this.journeyFrom,
    required this.journeyTo,
    required this.originalDepart,
  });

  final JourneyWatchSource source;
  final String stationIdentifier;
  final String lineId;
  final bool travelTowardListEnd;
  final int toStationIndex;
  final DateTime expectedBoardTime;
  final String lineLabel;
  final String stationName;
  final String journeyFrom;
  final String journeyTo;
  final String originalDepart;

  @override
  bool operator ==(Object other) {
    return other is JourneyWatchTarget &&
        other.source == source &&
        other.stationIdentifier == stationIdentifier &&
        other.lineId == lineId &&
        other.travelTowardListEnd == travelTowardListEnd &&
        other.toStationIndex == toStationIndex &&
        other.expectedBoardTime == expectedBoardTime &&
        other.lineLabel == lineLabel &&
        other.stationName == stationName &&
        other.journeyFrom == journeyFrom &&
        other.journeyTo == journeyTo &&
        other.originalDepart == originalDepart;
  }

  @override
  int get hashCode => Object.hash(
    source,
    stationIdentifier,
    lineId,
    travelTowardListEnd,
    toStationIndex,
    expectedBoardTime,
    lineLabel,
    stationName,
    journeyFrom,
    journeyTo,
    originalDepart,
  );
}

JourneyWatchTarget? resolveJourneyWatchTarget(
  TransitJourney journey, {
  DateTime Function() now = DateTime.now,
}) {
  final ride = journey.firstRide;
  if (ride == null || !watchableLineStations.containsKey(ride.line)) {
    return null;
  }

  final fromStop = resolveTransitRouteStop(ride.from, lineId: ride.line);
  final toStop = resolveTransitRouteStop(ride.to, lineId: ride.line);
  if (fromStop == null || toStop == null) return null;
  // Fail closed if a resolver alias wins before its line hint (currently the
  // shared "South San Francisco" alias prefers Caltrain over BART).
  if (!fromStop.lineIds.contains(ride.line) ||
      !toStop.lineIds.contains(ride.line)) {
    return null;
  }

  final fromIndex = _stationIndex(ride.line, ride.from);
  final toIndex = _stationIndex(ride.line, ride.to);
  if (fromIndex == null || toIndex == null || fromIndex == toIndex) {
    return null;
  }

  final departMinutes = _tryParseClockMinutes(journey.depart);
  if (departMinutes == null) return null;

  final currentTime = now();
  var departure = currentTime.isUtc
      ? DateTime.utc(
          currentTime.year,
          currentTime.month,
          currentTime.day,
          departMinutes ~/ 60,
          departMinutes % 60,
        )
      : DateTime(
          currentTime.year,
          currentTime.month,
          currentTime.day,
          departMinutes ~/ 60,
          departMinutes % 60,
        );
  // Twenty minutes is a local tolerance: tapping shortly after the printed
  // time must not move an otherwise-current trip to tomorrow.
  if (departure.isBefore(currentTime.subtract(const Duration(minutes: 20)))) {
    departure = departure.add(const Duration(days: 1));
  }

  final firstRideIndex = journey.legs.indexOf(ride);
  final preRideMinutes = journey.legs
      .take(firstRideIndex)
      .fold<int>(0, (total, leg) => total + leg.minutes);

  final source = ride.line == 'caltrain'
      ? JourneyWatchSource.caltrain511
      : JourneyWatchSource.bart;
  final stationIdentifier = switch (source) {
    JourneyWatchSource.bart => fromStop.bartAbbr,
    JourneyWatchSource.caltrain511 => fromStop.name,
  };
  if (stationIdentifier == null || stationIdentifier.trim().isEmpty) {
    return null;
  }

  return JourneyWatchTarget(
    source: source,
    stationIdentifier: stationIdentifier,
    lineId: ride.line,
    travelTowardListEnd: fromIndex < toIndex,
    toStationIndex: toIndex,
    expectedBoardTime: departure.add(Duration(minutes: preRideMinutes)),
    lineLabel: lineFor(ride.line).label,
    stationName: fromStop.name,
    journeyFrom: journey.from,
    journeyTo: journey.to,
    originalDepart: journey.depart,
  );
}

enum WatchMatchStatus { matched, missing, unknown }

class WatchMatch {
  const WatchMatch.matched({required this.driftMinutes, required this.row})
    : status = WatchMatchStatus.matched;

  const WatchMatch.missing()
    : status = WatchMatchStatus.missing,
      driftMinutes = null,
      row = null;

  const WatchMatch.unknown()
    : status = WatchMatchStatus.unknown,
      driftMinutes = null,
      row = null;

  final WatchMatchStatus status;
  final int? driftMinutes;
  final LiveDeparture? row;
}

WatchMatch matchWatchedDeparture(
  LiveDepartureBoard board,
  JourneyWatchTarget target,
  DateTime now,
) {
  if (board.departures.isEmpty) return const WatchMatch.unknown();

  final lineRows = board.departures
      .where((departure) => departure.line == target.lineId)
      .toList();
  if (lineRows.isEmpty) return const WatchMatch.unknown();

  final directionRows = lineRows.where(
    (departure) => _isDirectionCompatible(departure, target),
  );
  final expectedMinutes = math.max(
    0,
    target.expectedBoardTime.difference(now).inMinutes,
  );

  LiveDeparture? closest;
  var closestDistance = 1 << 30;
  for (final row in directionRows) {
    final distance = (row.minutes - expectedMinutes).abs();
    if (distance < closestDistance) {
      closest = row;
      closestDistance = distance;
    }
  }

  if (closest != null) {
    if (closestDistance > 6) return const WatchMatch.missing();
    return WatchMatch.matched(
      driftMinutes: closest.minutes - expectedMinutes,
      row: closest,
    );
  }

  return now.isAfter(target.expectedBoardTime)
      ? const WatchMatch.missing()
      : const WatchMatch.unknown();
}

int? _stationIndex(String lineId, String stationText) {
  final stations = watchableLineStations[lineId];
  final stop = resolveTransitRouteStop(stationText, lineId: lineId);
  if (stations == null || stop == null) return null;

  for (var index = 0; index < stations.length; index++) {
    final candidate = resolveTransitRouteStop(stations[index], lineId: lineId);
    if (candidate?.id == stop.id) return index;
  }
  return null;
}

bool _isDirectionCompatible(
  LiveDeparture departure,
  JourneyWatchTarget target,
) {
  final destinationIndex = _stationIndex(target.lineId, departure.destination);
  if (destinationIndex == null) return false;
  return target.travelTowardListEnd
      ? destinationIndex >= target.toStationIndex
      : destinationIndex <= target.toStationIndex;
}

int? _tryParseClockMinutes(String value) {
  final match = RegExp(
    r'(\d{1,2}):(\d{2})(?:\s*([ap])\.?m\.?)?',
    caseSensitive: false,
  ).firstMatch(value);
  if (match == null) return null;

  var hour = int.tryParse(match.group(1) ?? '');
  final minute = int.tryParse(match.group(2) ?? '');
  if (hour == null || minute == null || minute > 59) return null;

  final suffix = match.group(3)?.toLowerCase();
  if (suffix != null) {
    if (hour < 1 || hour > 12) return null;
    if (suffix == 'a' && hour == 12) hour = 0;
    if (suffix == 'p' && hour != 12) hour += 12;
  } else if (hour > 23) {
    return null;
  }

  // Keep conversion aligned with the app-wide clock helpers.
  return parseClockMinutes(formatClockMinutes(hour * 60 + minute));
}
