import 'dart:convert';
import 'dart:math' as math;

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_common.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/util/http_json.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:http/http.dart' as http;

enum TransitRoutingPreference {
  fewerTransfers('FEWER_TRANSFERS'),
  lessWalking('LESS_WALKING');

  const TransitRoutingPreference(this.apiValue);
  final String apiValue;
}

abstract class TransitRouteClient {
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  });
  void close();
}

class GoogleRoutesTransitException implements Exception {
  const GoogleRoutesTransitException(this.message);
  final String message;
  @override
  String toString() => 'GoogleRoutesTransitException: $message';
}

class GoogleRoutesTransitClient
    extends JsonHttpClient<GoogleRoutesTransitException>
    implements TransitRouteClient {
  GoogleRoutesTransitClient({
    super.httpClient,
    String? apiKey,
    this.baseUrl = 'https://routes.googleapis.com',
    super.timeout = const Duration(seconds: 8),
  }) : apiKey = googleRoutesApiKey(explicit: apiKey);

  static const defaultFieldMask =
      'routes.duration,routes.travelAdvisory.transitFare,'
      'routes.legs.steps.travelMode,routes.legs.steps.staticDuration,'
      'routes.legs.steps.transitDetails';
  final String apiKey;
  final String baseUrl;

  @override
  GoogleRoutesTransitException buildException(
    String message, {
    int? statusCode,
  }) => GoogleRoutesTransitException(message);

  @override
  GoogleRoutesTransitException errorForResponse(http.Response response) =>
      GoogleRoutesTransitException(routesErrorMessage(response));

  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    final key = apiKey.trim();
    if (key.isEmpty) {
      _fail('GOOGLE_MAPS_API_KEY or GOOGLE_ROUTES_API_KEY is required.');
    }
    final decoded = await requestJson(
      () => httpClient.post(
        resolveApiPath(baseUrl, '/directions/v2:computeRoutes'),
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': key,
          'X-Goog-FieldMask': defaultFieldMask,
        },
        body: jsonEncode({
          'origin': waypoint(origin),
          'destination': waypoint(destination),
          'travelMode': 'TRANSIT',
          if (departureTime != null)
            'departureTime': departureTime.toUtc().toIso8601String(),
          if (routingPreference case final p?)
            'transitPreferences': {'routingPreference': p.apiValue},
        }),
      ),
      timeoutMessage: 'Google Routes request timed out',
      formatMessage: 'Google Routes returned invalid JSON',
      networkPrefix: 'Google Routes request failed',
    );
    return _parseJourney(decoded, originName, destinationName, departureTime);
  }
}

class GoogleRoutesTransitJourney {
  const GoogleRoutesTransitJourney({
    required this.from,
    required this.to,
    required this.departClock,
    required this.arriveClock,
    required this.durationMinutes,
    required this.changes,
    required this.legs,
    this.fare = '',
    this.departureDateTime,
    this.arrivalDateTime,
  });

  final String from;
  final String to;
  final String departClock;
  final String arriveClock;
  final int durationMinutes;
  final int changes;
  final String fare;
  final List<GoogleRoutesTransitLeg> legs;
  final DateTime? departureDateTime;
  final DateTime? arrivalDateTime;

  Map<String, Object?> toTransitJourneyJson({
    bool recommended = true,
    String tag = 'Planner-backed',
  }) => {
    'recommended': recommended,
    'tag': tag,
    'from': from,
    'to': to,
    'depart': departClock,
    'arrive': arriveClock,
    'duration': durationMinutes,
    'changes': changes,
    'fare': fare,
    'crowd': 'Some seats',
    'legs': [for (final leg in legs) leg.toTransitJourneyJson()],
  }..removeWhere((_, v) => v == null || v == '');

  String toPromptFacts({String? label}) =>
      '${label ?? '$from to $to'}: $departClock-$arriveClock '
      '($durationMinutes min, '
      '${changes == 0 ? 'direct' : '$changes change${changes == 1 ? '' : 's'}'}'
      '${fare.isEmpty ? '' : ', $fare'}).';
}

class GoogleRoutesTransitLeg {
  const GoogleRoutesTransitLeg._(
    this.type,
    this.durationMinutes, {
    this.to = '',
    this.station = '',
  }) : lineId = '',
       from = '',
       stopCount = null,
       lineColor = '',
       lineLabel = '',
       operatorName = '';

  const GoogleRoutesTransitLeg.ride({
    required this.durationMinutes,
    required this.lineId,
    required this.from,
    required this.to,
    this.stopCount,
    this.lineColor = '',
    this.lineLabel = '',
    this.operatorName = '',
  }) : type = 'ride',
       station = '';

  const GoogleRoutesTransitLeg.walk({
    required int durationMinutes,
    required String to,
  }) : this._('walk', durationMinutes, to: to);

  const GoogleRoutesTransitLeg.change({
    required int durationMinutes,
    required String station,
  }) : this._('change', durationMinutes, station: station);

  final String type;
  final String lineId;
  final String from;
  final String to;
  final String station;
  final int durationMinutes;
  final int? stopCount;
  final String lineColor;
  final String lineLabel;
  final String operatorName;

  Map<String, Object?> toTransitJourneyJson() => {
    'type': type,
    'line': lineId,
    'from': from,
    'to': to,
    'station': station,
    'mins': durationMinutes,
    'stops': stopCount,
    'lineColor': lineColor,
    'lineLabel': lineLabel,
    'operatorName': operatorName,
  }..removeWhere((_, v) => v == null || v == '');
}

Never _fail(String message) => throw GoogleRoutesTransitException(message);

GoogleRoutesTransitJourney _parseJourney(
  Object? data,
  String from,
  String to,
  DateTime? fallback,
) {
  final routes = j.strictMapList(j.map(data)['routes']);
  if (routes.isEmpty) _fail('Google Routes did not return a transit route');
  final route = routes.first;
  final legs = <GoogleRoutesTransitLeg>[];
  DateTime? firstDep;
  DateTime? lastArr;
  DateTime? prevArr;
  GoogleRoutesTransitLeg? prevRide;
  var lead = 0;
  var trail = 0;
  var walkSec = 0.0;

  void flushWalk(String target) {
    if (walkSec <= 0) return;
    final m = minutesFromSeconds(walkSec);
    walkSec = 0;
    final dest = target.trim().isEmpty ? 'next stop' : target;
    legs.add(GoogleRoutesTransitLeg.walk(durationMinutes: m, to: dest));
    prevRide == null ? lead += m : trail += m;
  }

  for (final step
      in j
          .strictMapList(route['legs'])
          .expand((l) => j.strictMapList(l['steps']))) {
    final td = j.map(step['transitDetails']);
    if (td.isEmpty) {
      if (j.trimmedString(step['travelMode']).toUpperCase() == 'WALK') {
        walkSec += _stepSec(step);
      }
      continue;
    }
    final stops = j.map(td['stopDetails']);
    final line = j.map(td['transitLine']);
    final id = transitLineIdFor(line, j.map(line['vehicle']));
    final st = regionalLineIds.contains(id) ? transitLineStyleFor(line) : null;
    final dep = DateTime.tryParse(j.trimmedString(stops['departureTime']));
    final raw = DateTime.tryParse(j.trimmedString(stops['arrivalTime']));
    final mins =
        _minutesBetween(dep, raw) ?? minutesFromSeconds(_stepSec(step));
    final arr = dep != null && (raw?.isAfter(dep) ?? false)
        ? raw
        : dep?.add(Duration(minutes: mins));
    final leg = GoogleRoutesTransitLeg.ride(
      durationMinutes: mins,
      lineId: id,
      from: j.trimmedString(j.map(stops['departureStop'])['name']),
      to: j.trimmedString(j.map(stops['arrivalStop'])['name']),
      stopCount: j.strictNullableInteger(td['stopCount']),
      lineColor: st?.colorHex ?? '',
      lineLabel: st?.label ?? '',
      operatorName: st?.operatorName ?? '',
    );
    flushWalk(leg.from);
    final gap = prevRide == null ? null : _minutesBetween(prevArr, dep);
    if (gap != null && gap > trail) {
      final at = leg.from.isNotEmpty
          ? leg.from
          : (prevRide!.to.isEmpty ? 'transfer stop' : prevRide.to);
      final w = gap - trail;
      legs.add(GoogleRoutesTransitLeg.change(durationMinutes: w, station: at));
    }
    legs.add(leg);
    firstDep ??= dep;
    lastArr = arr ?? lastArr;
    prevArr = arr;
    prevRide = leg;
    trail = 0;
  }
  flushWalk(to);
  if (legs.isEmpty) _fail('Google Routes did not return transit route steps');

  final rm = durationMinutes(route['duration']);
  final dur = rm > 0 ? rm : legs.fold<int>(0, (t, l) => t + l.durationMinutes);
  final dep = firstDep?.subtract(Duration(minutes: lead)) ?? fallback;
  final arr =
      lastArr?.add(Duration(minutes: trail)) ??
      dep?.add(Duration(minutes: dur));
  return GoogleRoutesTransitJourney(
    from: from,
    to: to,
    departClock: _clock(dep),
    arriveClock: _clock(arr),
    durationMinutes: dur,
    changes: math.max(0, legs.where((l) => l.type == 'ride').length - 1),
    fare: fareText(route),
    legs: legs,
    departureDateTime: dep,
    arrivalDateTime: arr,
  );
}

double _stepSec(j.JsonObject s) {
  final a = durationSeconds(s['staticDuration']);
  final b = a > 0 ? a : durationSeconds(s['duration']);
  return b > 0 ? b : 60;
}

int? _minutesBetween(DateTime? depart, DateTime? arrive) {
  if (depart == null || arrive == null) return null;
  final s = arrive.difference(depart).inSeconds;
  return s <= 0 ? null : math.max(1, (s / 60).round());
}

String _clock(DateTime? v) {
  if (v == null) return '--:--';
  final l = v.isUtc ? v.toLocal() : v;
  return formatClockMinutes(l.hour * 60 + l.minute);
}
