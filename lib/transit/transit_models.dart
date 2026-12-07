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
    var oakDelta = 0;
    final legs = <TransitLeg>[];
    for (final leg
        in json_value.mapList(json['legs']).map(TransitLeg.fromJson)) {
      if (_isOakConnectorRide(leg)) {
        oakDelta += oakAirportConnectorMinutes - leg.minutes;
        legs.add(
          leg.copyWith(
            minutes: oakAirportConnectorMinutes,
            stops: oakAirportConnectorStops,
          ),
        );
      } else {
        legs.add(leg);
      }
    }
    final legDuration = legs.fold<int>(0, (t, l) => t + l.minutes);
    final depart = json_value.string(json['depart'], '--:--');
    final departMins = tryParseClockMinutes(depart);
    final rawSupplied = json_value.integer(json['duration']);
    final duration = oakDelta != 0 && legDuration > 0
        ? legDuration
        : (rawSupplied > 0 ? rawSupplied : legDuration);
    var arrive = json_value.string(json['arrive']);
    if (departMins != null &&
        (arrive.trim().isEmpty || arrive.trim() == '--:--' || oakDelta != 0)) {
      arrive = duration > 0 ? formatClockMinutes(departMins + duration) : '';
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
    return RegExp(r'^[\d.,\s\-–]+$').hasMatch(text) ? '\$$text' : text;
  }

  bool get hasUsableTiming =>
      duration > 0 &&
      tryParseClockMinutes(depart) != null &&
      legs.any((leg) => leg.minutes > 0);

  Map<String, Object?> toJson() => {
    'from': from,
    'to': to,
    'depart': depart,
    'arrive': arrive,
    'duration': duration,
    'changes': changes,
    if (fare.isNotEmpty) 'fare': fare,
    if (crowd.isNotEmpty) 'crowd': crowd,
    if (recommended) 'recommended': recommended,
    if (tag.isNotEmpty) 'tag': tag,
    'legs': [for (final leg in legs) leg.toJson()],
  };
}

enum TransitLegType { ride, change, walk }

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

  factory TransitLeg.fromJson(Map<String, Object?> json) => TransitLeg(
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

  TransitLeg copyWith({int? minutes, int? stops}) => TransitLeg(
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

  TransitLine get resolvedLine => resolvedLineFor(
    id: line,
    colorHex: lineColor,
    label: lineLabel,
    operatorName: operatorName,
  );

  Map<String, Object?> toJson() => switch (type) {
    TransitLegType.ride => {
      'type': 'ride',
      'line': line,
      'from': from,
      'to': to,
      'mins': minutes,
      'stops': ?stops,
      if (lineColor.isNotEmpty) 'lineColor': lineColor,
      if (lineLabel.isNotEmpty) 'lineLabel': lineLabel,
      if (operatorName.isNotEmpty) 'operatorName': operatorName,
    },
    TransitLegType.change => {
      'type': 'change',
      'station': station,
      'mins': minutes,
    },
    TransitLegType.walk => {
      'type': 'walk',
      if (from.isNotEmpty) 'from': from,
      'to': to,
      'mins': minutes,
    },
  };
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

  factory TransitDeparture.fromJson(Map<String, Object?> json) =>
      TransitDeparture(
        line: json_value.string(json['line'], fallbackTransitLine.id),
        destination: json_value.string(json['dest'], 'Train'),
        platform: json_value.nullableString(json['plat']),
        minutes: json_value.integer(json['mins']),
        live: json_value.boolean(json['live'], fallback: false),
        lineLabel: json_value.nullableString(json['lineLabel']),
        operatorName: json_value.nullableString(json['operatorName']),
        operatorId: json_value.nullableString(json['operatorId']),
        mode: json_value.nullableString(json['mode']),
        serviceTime: switch (json['serviceTime']) {
          final DateTime dt => dt,
          final v => DateTime.tryParse(json_value.string(v)),
        },
        serviceTimeKind: json_value.nullableString(json['serviceTimeKind']),
        timeStatusLabel: json_value.nullableString(json['timeStatusLabel']),
        lineColorHex: json_value.nullableString(json['lineColor']),
      );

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

enum TransitTimelineStepKind { origin, ride, change, walk, destination }

class TransitTimelineStep {
  const TransitTimelineStep({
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

class TransitTimeline {
  const TransitTimeline({required this.steps, required this.arrive});

  factory TransitTimeline.fromJourney(TransitJourney journey) {
    var time = parseClockMinutes(journey.depart);
    final steps = <TransitTimelineStep>[
      TransitTimelineStep(
        kind: TransitTimelineStepKind.origin,
        station: journey.from,
        time: formatClockMinutes(time),
      ),
    ];
    for (final leg in journey.legs) {
      final start = formatClockMinutes(time);
      time += leg.minutes;
      steps.add(switch (leg.type) {
        TransitLegType.ride => TransitTimelineStep(
          kind: TransitTimelineStepKind.ride,
          time: start,
          line: leg.line,
          to: leg.to,
          minutes: leg.minutes,
          stops: leg.stops,
          lineColor: leg.lineColor,
          lineLabel: leg.lineLabel,
          operatorName: leg.operatorName,
        ),
        TransitLegType.change => TransitTimelineStep(
          kind: TransitTimelineStepKind.change,
          time: start,
          station: leg.station,
          minutes: leg.minutes,
        ),
        TransitLegType.walk => TransitTimelineStep(
          kind: TransitTimelineStepKind.walk,
          time: start,
          to: leg.to,
          minutes: leg.minutes,
        ),
      });
    }
    final arrive = journey.arrive.isEmpty
        ? formatClockMinutes(time)
        : journey.arrive;
    steps.add(
      TransitTimelineStep(
        kind: TransitTimelineStepKind.destination,
        station: journey.to,
        time: arrive,
      ),
    );
    return TransitTimeline(steps: steps, arrive: arrive);
  }

  final List<TransitTimelineStep> steps;
  final String arrive;
}

bool _isOakConnectorRide(TransitLeg leg) {
  if (leg.type != TransitLegType.ride ||
      leg.line != oakAirportConnectorLineId) {
    return false;
  }
  int kind(String value) {
    final norm = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    if (norm == 'cols' || norm == 'coliseum' || norm == 'coliseumbart') {
      return 1;
    }
    if (const {
      'oak',
      'oakl',
      'oakairport',
      'oaklandairport',
      'oaklandinternationalairport',
    }.contains(norm)) {
      return 2;
    }
    return 0;
  }

  final f = kind(leg.from);
  final t = kind(leg.to);
  return (f == 1 && t == 2) || (f == 2 && t == 1);
}

int? tryParseClockMinutes(String value) {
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
  return (hour * 60 + minute) % 1440;
}

int parseClockMinutes(String value) => tryParseClockMinutes(value) ?? 0;

String formatClockMinutes(int minutes) {
  final n = minutes % 1440;
  return '${n ~/ 60}:${(n % 60).toString().padLeft(2, '0')}';
}

String transitJourneyStateKey(TransitJourney j) {
  final legs = j.legs
      .map(
        (l) =>
            '${l.type.name}:${l.line}:${l.from}:${l.to}:${l.station}:'
            '${l.minutes}:${l.stops}',
      )
      .join('|');
  return '${j.from}|${j.to}|${j.depart}|${j.arrive}|${j.duration}|'
      '${j.changes}|$legs';
}
