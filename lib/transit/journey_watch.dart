import 'package:bayhop/location/bay_area_transit_stops.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/transit/transit_route_geometry.dart';
import 'package:flutter/foundation.dart';

const _watchableLineIds = {
  'bart-red',
  'bart-yellow',
  'bart-orange',
  'bart-green',
  'bart-blue',
  'caltrain',
};

final Map<String, List<String>> watchableLineStations = Map.unmodifiable({
  for (final id in _watchableLineIds)
    id: [
      for (final stopId in lineStopSequences[id]!)
        bayAreaTransitStopsById[stopId]!.name,
    ],
});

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

  /// Matches the same logical journey regardless of clock-rollover shifts on
  /// [expectedBoardTime].
  bool sameJourneyAs(JourneyWatchTarget other) =>
      other.source == source &&
      other.stationIdentifier == stationIdentifier &&
      other.lineId == lineId &&
      other.travelTowardListEnd == travelTowardListEnd &&
      other.toStationIndex == toStationIndex &&
      other.journeyFrom == journeyFrom &&
      other.journeyTo == journeyTo &&
      other.originalDepart == originalDepart;

  @override
  bool operator ==(Object other) =>
      other is JourneyWatchTarget &&
      sameJourneyAs(other) &&
      other.expectedBoardTime == expectedBoardTime &&
      other.lineLabel == lineLabel &&
      other.stationName == stationName;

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
  if (ride == null || !_watchableLineIds.contains(ride.line)) return null;

  final fromStop = resolveTransitRouteStop(ride.from, lineId: ride.line);
  final toStop = resolveTransitRouteStop(ride.to, lineId: ride.line);
  if (fromStop == null ||
      toStop == null ||
      !fromStop.lineIds.contains(ride.line) ||
      !toStop.lineIds.contains(ride.line)) {
    return null;
  }

  final seq = lineStopSequences[ride.line];
  if (seq == null) return null;
  final fromIdx = seq.indexOf(fromStop.id);
  final toIdx = seq.indexOf(toStop.id);
  if (fromIdx < 0 || toIdx < 0 || fromIdx == toIdx) return null;

  final departMins = tryParseClockMinutes(journey.depart);
  if (departMins == null) return null;

  final current = now();
  var departure = current.isUtc
      ? DateTime.utc(
          current.year,
          current.month,
          current.day,
          departMins ~/ 60,
          departMins % 60,
        )
      : DateTime(
          current.year,
          current.month,
          current.day,
          departMins ~/ 60,
          departMins % 60,
        );
  if (departure.isBefore(current.subtract(const Duration(minutes: 20)))) {
    departure = departure.add(const Duration(days: 1));
  }

  final preRideMins = journey.legs
      .take(journey.legs.indexOf(ride))
      .fold<int>(0, (t, l) => t + l.minutes);
  final source = ride.line == 'caltrain'
      ? JourneyWatchSource.caltrain511
      : JourneyWatchSource.bart;
  final stationId = source == JourneyWatchSource.bart
      ? fromStop.bartAbbr
      : fromStop.name;
  if (stationId == null || stationId.trim().isEmpty) return null;

  return JourneyWatchTarget(
    source: source,
    stationIdentifier: stationId,
    lineId: ride.line,
    travelTowardListEnd: fromIdx < toIdx,
    toStationIndex: toIdx,
    expectedBoardTime: departure.add(Duration(minutes: preRideMins)),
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
  final lineRows = [
    for (final d in board.departures)
      if (d.line == target.lineId) d,
  ];
  if (lineRows.isEmpty) return const WatchMatch.unknown();

  final seq = lineStopSequences[target.lineId];
  final expectedMins = (target.expectedBoardTime.difference(now).inSeconds / 60)
      .round();

  int destinationIndex(String raw) {
    if (seq == null) return -1;
    final parts = raw.contains('/') ? raw.split('/') : [raw];
    var best = -1;
    for (final part in parts) {
      final stop = resolveTransitRouteStop(part, lineId: target.lineId);
      final idx = stop == null ? -1 : seq.indexOf(stop.id);
      if (idx < 0) continue;
      if (best < 0 || (target.travelTowardListEnd ? idx > best : idx < best)) {
        best = idx;
      }
    }
    if (best >= 0) return best;
    final whole = resolveTransitRouteStop(raw, lineId: target.lineId);
    return whole == null ? -1 : seq.indexOf(whole.id);
  }

  LiveDeparture? closest;
  var closestDist = 1 << 30;
  for (final row in lineRows) {
    final destIdx = destinationIndex(row.destination);
    if (destIdx < 0) continue;
    final compatible = target.travelTowardListEnd
        ? destIdx >= target.toStationIndex
        : destIdx <= target.toStationIndex;
    if (!compatible) continue;

    final dist = (row.minutes - expectedMins).abs();
    if (dist < closestDist) {
      closest = row;
      closestDist = dist;
    }
  }

  if (closest != null) {
    return closestDist > 6
        ? const WatchMatch.missing()
        : WatchMatch.matched(
            driftMinutes: closest.minutes - expectedMins,
            row: closest,
          );
  }
  return now.isAfter(target.expectedBoardTime)
      ? const WatchMatch.missing()
      : const WatchMatch.unknown();
}
