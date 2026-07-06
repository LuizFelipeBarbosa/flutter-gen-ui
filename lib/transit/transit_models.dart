import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/util/json.dart' as json_value;

class TransitJourney {
  const TransitJourney({
    required this.from,
    required this.to,
    required this.depart,
    required this.arrive,
    required this.duration,
    required this.changes,
    required this.fare,
    required this.crowd,
    required this.legs,
    required this.recommended,
    required this.tag,
  });

  factory TransitJourney.fromJson(Map<String, Object?> json) {
    final rawLegs = json_value
        .mapList(json['legs'])
        .map(TransitLeg.fromJson)
        .toList();
    final legs = _normalizeOakConnectorLegs(rawLegs);
    final legDuration = legs.fold<int>(0, (total, leg) => total + leg.minutes);
    final depart = json_value.string(json['depart'], '--:--');
    final suppliedDuration = json_value.integer(json['duration']);
    final duration = suppliedDuration > 0 ? suppliedDuration : legDuration;

    var arrive = json_value.string(json['arrive']);
    if (!_hasUsableArrival(arrive)) {
      arrive = legDuration > 0
          ? formatClockMinutes(parseClockMinutes(depart) + legDuration)
          : '';
    }

    return TransitJourney(
      from: json_value.string(json['from'], 'Origin'),
      to: json_value.string(json['to'], 'Destination'),
      depart: depart,
      arrive: arrive,
      duration: duration,
      changes: json_value.integer(json['changes']),
      fare: json_value.string(json['fare']),
      crowd: json_value.string(json['crowd']),
      legs: legs,
      recommended: json_value.boolean(json['recommended'], fallback: false),
      tag: json_value.string(json['tag']),
    );
  }

  final String from;
  final String to;
  final String depart;
  final String arrive;
  final int duration;
  final int changes;
  final String fare;
  final String crowd;
  final List<TransitLeg> legs;
  final bool recommended;
  final String tag;

  TransitTimeline get timeline => TransitTimeline.fromJourney(this);

  TransitLeg? get firstRide {
    for (final leg in legs) {
      if (leg.type == TransitLegType.ride) return leg;
    }
    return null;
  }

  TransitLeg? get lastRide {
    for (final leg in legs.reversed) {
      if (leg.type == TransitLegType.ride) return leg;
    }
    return null;
  }

  String get fareLabel {
    final text = fare.trim();
    if (text.isEmpty) return '';
    // Bare amounts keep the historic dollar prefix; fares that already carry
    // a currency symbol or code render as supplied (£2.80, ¥210, 2.40 PLN).
    final bareAmount = RegExp(r'^[\d.,\s\-–]+$').hasMatch(text);
    return bareAmount ? '\$$text' : text;
  }

  String get factsLabel {
    final changeText = changes == 0
        ? 'Direct'
        : changes == 1
        ? '1 change'
        : '$changes changes';
    if (fareLabel.isEmpty) return changeText;
    return '$changeText - $fareLabel';
  }

  bool get hasUsableTiming {
    if (duration <= 0) return false;
    if (depart.isEmpty || depart == '--:--') return false;
    return legs.any((leg) => leg.minutes > 0);
  }
}

enum TransitLegType { ride, change, walk }

bool _hasUsableArrival(String arrive) {
  final normalized = arrive.trim();
  return normalized.isNotEmpty && normalized != '--:--';
}

class TransitLeg {
  const TransitLeg({
    required this.type,
    required this.minutes,
    this.line = '',
    this.from = '',
    this.to = '',
    this.station = '',
    this.stops,
    this.lineColor = '',
    this.lineLabel = '',
    this.operatorName = '',
  });

  factory TransitLeg.fromJson(Map<String, Object?> json) {
    return TransitLeg(
      type: switch (json_value.string(json['type'])) {
        'change' => TransitLegType.change,
        'walk' => TransitLegType.walk,
        _ => TransitLegType.ride,
      },
      line: json_value.string(json['line']),
      from: json_value.string(json['from']),
      to: json_value.string(json['to']),
      station: json_value.string(json['station']),
      minutes: json_value.integer(json['mins']),
      stops: json_value.nullableInteger(json['stops']),
      lineColor: json_value.string(json['lineColor']),
      lineLabel: json_value.string(json['lineLabel']),
      operatorName: json_value.string(json['operatorName']),
    );
  }

  TransitLeg copyWith({
    int? minutes,
    int? stops,
  }) {
    return TransitLeg(
      type: type,
      line: line,
      from: from,
      to: to,
      station: station,
      minutes: minutes ?? this.minutes,
      stops: stops ?? this.stops,
      lineColor: lineColor,
      lineLabel: lineLabel,
      operatorName: operatorName,
    );
  }

  final TransitLegType type;
  final String line;
  final String from;
  final String to;
  final String station;
  final int minutes;
  final int? stops;
  final String lineColor;
  final String lineLabel;
  final String operatorName;

  TransitLine get resolvedLine => resolvedLineFor(
    id: line,
    colorHex: lineColor,
    label: lineLabel,
    operatorName: operatorName,
  );
}

class TransitDeparture {
  const TransitDeparture({
    required this.line,
    required this.destination,
    required this.minutes,
    this.platform,
    this.live = false,
    this.lineLabel,
    this.operatorName,
    this.operatorId,
    this.mode,
    this.serviceTime,
    this.serviceTimeKind,
    this.timeStatusLabel,
    this.lineColorHex,
  });

  factory TransitDeparture.fromJson(Map<String, Object?> json) {
    return TransitDeparture(
      line: json_value.string(json['line'], fallbackTransitLine.id),
      destination: json_value.string(json['dest'], 'Train'),
      platform: json_value.nullableString(json['plat']),
      minutes: json_value.integer(json['mins']),
      live: json_value.boolean(json['live'], fallback: false),
      lineLabel: json_value.nullableString(json['lineLabel']),
      operatorName: json_value.nullableString(json['operatorName']),
      operatorId: json_value.nullableString(json['operatorId']),
      mode: json_value.nullableString(json['mode']),
      serviceTime: _dateTime(json['serviceTime']),
      serviceTimeKind: json_value.nullableString(json['serviceTimeKind']),
      timeStatusLabel: json_value.nullableString(json['timeStatusLabel']),
      lineColorHex: json_value.nullableString(json['lineColor']),
    );
  }

  final String line;
  final String destination;
  final String? platform;
  final int minutes;
  final bool live;
  final String? lineLabel;
  final String? operatorName;
  final String? operatorId;
  final String? mode;
  final DateTime? serviceTime;
  final String? serviceTimeKind;
  final String? timeStatusLabel;
  final String? lineColorHex;

  String get etaLabel => minutes <= 0 ? 'Now' : '$minutes min';

  TransitLine get resolvedLine => resolvedLineFor(
    id: line,
    colorHex: lineColorHex,
    label: lineLabel,
    operatorName: operatorName,
  );
}

class TransitTimeline {
  const TransitTimeline({required this.steps, required this.arrive});

  factory TransitTimeline.fromJourney(TransitJourney journey) {
    var time = parseClockMinutes(journey.depart);
    final steps = <TransitTimelineStep>[
      TransitTimelineStep.origin(
        station: journey.from,
        time: formatClockMinutes(time),
      ),
    ];

    for (final leg in journey.legs) {
      final start = time;
      time += leg.minutes;
      switch (leg.type) {
        case TransitLegType.ride:
          steps.add(
            TransitTimelineStep.ride(
              line: leg.line,
              to: leg.to,
              minutes: leg.minutes,
              stops: leg.stops,
              startTime: formatClockMinutes(start),
              lineColor: leg.lineColor,
              lineLabel: leg.lineLabel,
              operatorName: leg.operatorName,
            ),
          );
        case TransitLegType.change:
          steps.add(
            TransitTimelineStep.change(
              station: leg.station,
              minutes: leg.minutes,
              time: formatClockMinutes(start),
            ),
          );
        case TransitLegType.walk:
          steps.add(
            TransitTimelineStep.walk(
              to: leg.to,
              minutes: leg.minutes,
              startTime: formatClockMinutes(start),
            ),
          );
      }
    }

    final computedArrive = journey.arrive.isEmpty
        ? formatClockMinutes(time)
        : journey.arrive;
    steps.add(
      TransitTimelineStep.destination(
        station: journey.to,
        time: computedArrive,
      ),
    );
    return TransitTimeline(steps: steps, arrive: computedArrive);
  }

  final List<TransitTimelineStep> steps;
  final String arrive;
}

enum TransitTimelineStepKind { origin, ride, change, walk, destination }

class TransitTimelineStep {
  const TransitTimelineStep._({
    required this.kind,
    required this.time,
    this.line = '',
    this.station = '',
    this.to = '',
    this.minutes = 0,
    this.stops,
    this.lineColor = '',
    this.lineLabel = '',
    this.operatorName = '',
  });

  factory TransitTimelineStep.origin({
    required String station,
    required String time,
  }) {
    return TransitTimelineStep._(
      kind: TransitTimelineStepKind.origin,
      station: station,
      time: time,
    );
  }

  factory TransitTimelineStep.ride({
    required String line,
    required String to,
    required int minutes,
    required String startTime,
    int? stops,
    String lineColor = '',
    String lineLabel = '',
    String operatorName = '',
  }) {
    return TransitTimelineStep._(
      kind: TransitTimelineStepKind.ride,
      line: line,
      to: to,
      minutes: minutes,
      stops: stops,
      time: startTime,
      lineColor: lineColor,
      lineLabel: lineLabel,
      operatorName: operatorName,
    );
  }

  factory TransitTimelineStep.change({
    required String station,
    required int minutes,
    required String time,
  }) {
    return TransitTimelineStep._(
      kind: TransitTimelineStepKind.change,
      station: station,
      minutes: minutes,
      time: time,
    );
  }

  factory TransitTimelineStep.walk({
    required String to,
    required int minutes,
    required String startTime,
  }) {
    return TransitTimelineStep._(
      kind: TransitTimelineStepKind.walk,
      to: to,
      minutes: minutes,
      time: startTime,
    );
  }

  factory TransitTimelineStep.destination({
    required String station,
    required String time,
  }) {
    return TransitTimelineStep._(
      kind: TransitTimelineStepKind.destination,
      station: station,
      time: time,
    );
  }

  final TransitTimelineStepKind kind;
  final String time;
  final String line;
  final String station;
  final String to;
  final int minutes;
  final int? stops;
  final String lineColor;
  final String lineLabel;
  final String operatorName;

  TransitLine get resolvedLine => resolvedLineFor(
    id: line,
    colorHex: lineColor,
    label: lineLabel,
    operatorName: operatorName,
  );
}

DateTime? _dateTime(Object? value) {
  if (value is DateTime) return value;
  final text = json_value.nullableString(value);
  if (text == null || text.isEmpty) return null;
  return DateTime.tryParse(text);
}

List<TransitLeg> _normalizeOakConnectorLegs(List<TransitLeg> legs) {
  return [
    for (final leg in legs)
      _isOakConnectorRide(leg)
          ? leg.copyWith(
              minutes: oakAirportConnectorMinutes,
              stops: oakAirportConnectorStops,
            )
          : leg,
  ];
}

bool _isOakConnectorRide(TransitLeg leg) {
  if (leg.type != TransitLegType.ride ||
      leg.line != oakAirportConnectorLineId) {
    return false;
  }

  final from = _oakConnectorStationKind(leg.from);
  final to = _oakConnectorStationKind(leg.to);
  return (from == _OakConnectorStation.coliseum &&
          to == _OakConnectorStation.oakAirport) ||
      (from == _OakConnectorStation.oakAirport &&
          to == _OakConnectorStation.coliseum);
}

enum _OakConnectorStation { coliseum, oakAirport }

_OakConnectorStation? _oakConnectorStationKind(String value) {
  final normalized = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return switch (normalized) {
    'cols' || 'coliseum' || 'coliseumbart' => _OakConnectorStation.coliseum,
    'oak' ||
    'oakl' ||
    'oakairport' ||
    'oaklandairport' ||
    'oaklandinternationalairport' => _OakConnectorStation.oakAirport,
    _ => null,
  };
}

/// Minutes since midnight parsed from an `H:MM` clock string; 0 when no
/// clock is present.
int parseClockMinutes(String value) {
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(value);
  if (match == null) return 0;
  final hours = int.tryParse(match.group(1) ?? '') ?? 0;
  final minutes = int.tryParse(match.group(2) ?? '') ?? 0;
  return hours * 60 + minutes;
}

/// An `H:MM` clock label for [minutes] since midnight, wrapping at 24h.
String formatClockMinutes(int minutes) {
  final normalized = minutes % 1440;
  final hours = normalized ~/ 60;
  final mins = normalized % 60;
  return '$hours:${mins.toString().padLeft(2, '0')}';
}

/// A stable identity for a journey's data, used to run select-on-appear
/// side effects exactly once per distinct journey payload.
String transitJourneyStateKey(TransitJourney journey) {
  final legs = journey.legs
      .map(
        (leg) =>
            '${leg.type.name}:${leg.line}:${leg.from}:${leg.to}:'
            '${leg.station}:${leg.minutes}:${leg.stops}',
      )
      .join('|');
  return '${journey.from}|${journey.to}|${journey.depart}|${journey.arrive}|'
      '${journey.duration}|${journey.changes}|$legs';
}
