import 'package:bayhop/location/bay_area_transit_stops.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/material.dart';

class TransitLine {
  const TransitLine({
    required this.id,
    required this.operatorName,
    required this.label,
    required this.shortLabel,
    required this.color,
    required this.textColor,
  });

  final String id;
  final String operatorName;
  final String label;
  final String shortLabel;
  final Color color;
  final Color textColor;
}

class BartStation {
  const BartStation({required this.name, required this.abbr});

  final String name;
  final String abbr;
}

const String defaultBartApiKey = 'MW9S-E7SL-26DU-VV8V';
const String oakAirportConnectorLineId = 'bart-beige';
const int oakAirportConnectorMinutes = 9;
const int oakAirportConnectorStops = 1;
const String regionalBusLineId = 'regional-bus';
const String regionalRailLineId = 'regional-rail';
const String regionalFerryLineId = 'regional-ferry';
const String regionalTransitLineId = 'regional-transit';

const Set<String> regionalLineIds = {
  regionalBusLineId,
  regionalRailLineId,
  regionalFerryLineId,
  regionalTransitLineId,
};

const _lineTable = '''
bart-yellow|BART|Yellow Line||FFC72C|1A1300
bart-orange|BART|Orange Line||F4922A|1A0E00
bart-green|BART|Green Line||4DB848|06210A
bart-blue|BART|Blue Line||0091D2|FFFFFF
bart-red|BART|Red Line||ED1C24|FFFFFF
bart-beige|BART|OAK Airport||C7B299|1A1206
muni-j|Muni|J Church|J|E68A00|1A0E00
muni-k|Muni|K Ingleside|K|549BBE|06202B
muni-l|Muni|L Taraval|L|92278F|FFFFFF
muni-m|Muni|M Ocean View|M|008752|FFFFFF
muni-n|Muni|N Judah|N|005B9A|FFFFFF
muni-t|Muni|T Third|T|D31245|FFFFFF
caltrain|Caltrain|Caltrain||9B2D3A|FFFFFF
regional-bus|Transit|Bus||4F8F78|FFFFFF
regional-rail|Transit|Rail||5F78B8|FFFFFF
regional-ferry|Transit|Ferry||0086A8|FFFFFF
regional-transit|Transit|Line||7C8997|0C1622
''';

final Map<String, TransitLine> transitLines = Map.unmodifiable({
  for (final row in _lineTable.trim().split('\n'))
    if (row.split('|') case [
      final id,
      final op,
      final lbl,
      final sh,
      final bg,
      final fg,
    ])
      id: TransitLine(
        id: id,
        operatorName: op,
        label: lbl,
        shortLabel: sh,
        color: parseLineHexColor(bg)!,
        textColor: parseLineHexColor(fg)!,
      ),
});

const TransitLine fallbackTransitLine = TransitLine(
  id: 'unknown',
  operatorName: '',
  label: 'Line',
  shortLabel: '',
  color: Color(0xFF7C8997),
  textColor: Color(0xFF0C1622),
);

TransitLine lineFor(String? id) => transitLines[id] ?? fallbackTransitLine;

final _hexColorPattern = RegExp(r'^[0-9a-fA-F]{6}$');

String? normalizeLineHexColor(String? hex) {
  if (hex == null) return null;
  var value = hex.trim();
  if (value.startsWith('#')) value = value.substring(1);
  return _hexColorPattern.hasMatch(value) ? value.toUpperCase() : null;
}

/// Parses a 6-digit hex color; string-prefixed alpha avoids dart2js 32-bit
/// bitwise int corruption on web.
Color? parseLineHexColor(String? hex) {
  final normalized = normalizeLineHexColor(hex);
  return normalized == null
      ? null
      : Color(int.parse('ff$normalized', radix: 16));
}

TransitLine resolvedLineFor({
  String? id,
  String? colorHex,
  String? label,
  String? operatorName,
}) {
  final branded = transitLines[id];
  if (branded != null && !regionalLineIds.contains(id)) return branded;

  final bucket = branded ?? fallbackTransitLine;
  final color = parseLineHexColor(colorHex);
  final trimmedLabel = label?.trim() ?? '';
  final trimmedOp = operatorName?.trim() ?? '';
  if (color == null && trimmedLabel.isEmpty && trimmedOp.isEmpty) return bucket;

  return TransitLine(
    id: bucket.id,
    operatorName: trimmedOp.isEmpty ? bucket.operatorName : trimmedOp,
    label: trimmedLabel.isEmpty ? bucket.label : trimmedLabel,
    shortLabel: trimmedLabel.isEmpty ? bucket.shortLabel : trimmedLabel,
    color: color ?? bucket.color,
    textColor: color == null
        ? bucket.textColor
        : BayHopColors.contrastOn(color),
  );
}

String transitLineIdFor(
  Map<String, Object?> line,
  Map<String, Object?> vehicle,
) {
  final agencies = [
    for (final a in json_util.strictMapList(line['agencies']))
      json_util.trimmedString(a['name']),
  ].join(' ');
  final shortName = json_util.trimmedString(line['nameShort']);
  final hay =
      '$agencies ${json_util.trimmedString(line['name'])} $shortName '
              '${json_util.trimmedString(line['color'])} '
              '${json_util.trimmedString(vehicle['type'])}'
          .toLowerCase();

  if (hay.contains('bart') || hay.contains('bay area rapid transit')) {
    for (final e in bartColorLineIds.entries) {
      if (hay.contains(e.key.toLowerCase())) return e.value;
    }
    final shortUpper = shortName.toUpperCase();
    for (final e in _bartGtfsPrefixes.entries) {
      if (shortUpper == e.key || shortUpper.startsWith('${e.key}-')) {
        return e.value;
      }
    }
    final hex = normalizeLineHexColor(
      json_util.nullableTrimmedString(line['color']),
    );
    if (_bartGtfsHexLineIds[hex] case final id?) return id;
    if (hay.contains('oak')) return oakAirportConnectorLineId;
  }
  if (hay.contains('muni') ||
      hay.contains('sfmta') ||
      hay.contains('san francisco municipal')) {
    if (muniMetroLineIds[shortName.toUpperCase()] case final id?) return id;
  }
  if (hay.contains('caltrain')) return 'caltrain';
  if (hay.contains('ferry')) return regionalFerryLineId;
  if (hay.contains('bus')) return regionalBusLineId;
  if (hay.contains('rail') ||
      hay.contains('train') ||
      hay.contains('subway') ||
      hay.contains('metro') ||
      hay.contains('tram') ||
      hay.contains('monorail')) {
    return regionalRailLineId;
  }
  return regionalTransitLineId;
}

({String colorHex, String label, String operatorName}) transitLineStyleFor(
  Map<String, Object?> line,
) {
  final colorHex =
      normalizeLineHexColor(json_util.nullableTrimmedString(line['color'])) ??
      '';
  final short = json_util.trimmedString(line['nameShort']);
  final label = short.isNotEmpty
      ? short
      : json_util.trimmedString(line['name']);
  var operatorName = '';
  for (final a in json_util.strictMapList(line['agencies'])) {
    final name = json_util.trimmedString(a['name']);
    if (name.isNotEmpty) {
      operatorName = name;
      break;
    }
  }
  return (colorHex: colorHex, label: label, operatorName: operatorName);
}

const Map<String, String> _bartGtfsPrefixes = {
  'YL': 'bart-yellow',
  'OR': 'bart-orange',
  'GN': 'bart-green',
  'BL': 'bart-blue',
  'RD': 'bart-red',
  'BG': oakAirportConnectorLineId,
  'OAK': oakAirportConnectorLineId,
};

const Map<String, String> _bartGtfsHexLineIds = {
  'FFFF33': 'bart-yellow',
  'FFC72C': 'bart-yellow',
  'FF9933': 'bart-orange',
  'F4922A': 'bart-orange',
  '339933': 'bart-green',
  '4DB848': 'bart-green',
  '0099CC': 'bart-blue',
  '0091D2': 'bart-blue',
  'FF0000': 'bart-red',
  'ED1C24': 'bart-red',
  'D5CFA3': oakAirportConnectorLineId,
  'C7B299': oakAirportConnectorLineId,
};

const Map<String, String> bartColorLineIds = {
  'YELLOW': 'bart-yellow',
  'ORANGE': 'bart-orange',
  'GREEN': 'bart-green',
  'BLUE': 'bart-blue',
  'RED': 'bart-red',
  'BEIGE': oakAirportConnectorLineId,
};

const Map<String, String> muniMetroLineIds = {
  'J': 'muni-j',
  'K': 'muni-k',
  'L': 'muni-l',
  'M': 'muni-m',
  'N': 'muni-n',
  'T': 'muni-t',
};

const _extraBartAliasTable = '''
montgomery|MONT,powell|POWL,civic|CIVC,16th|16TH,24th|24TH,12th|12TH
oakland city center|12TH,downtown oakland|12TH,19th|19TH,berkeley|DBRK
del norte|DELN,pittsburg center|PCTR,pittsburg|PITT,bay point|PITT,bayfair|BAYF,berryessa|BERY
north san jose|BERY,west dublin|WDUB,dublin|DUBL,pleasanton|DUBL,balboa|BALB
daly|DALY,south sf|SSAN,sf airport|SFIA,san francisco international|SFIA
san francisco airport|SFIA,oak airport|OAKL,oakland international|OAKL
''';

final Map<String, BartStation> _bartByAbbr = Map.unmodifiable({
  for (final s in bayAreaTransitStops)
    if (s.mode == TransitStopMode.bart && s.bartAbbr != null)
      ?s.bartAbbr: BartStation(name: s.name, abbr: s.bartAbbr!),
});

final List<MapEntry<String, BartStation>> bartStationAliases = () {
  final map = <String, BartStation>{
    for (final s in _bartByAbbr.values) s.name.toLowerCase(): s,
  };
  for (final pair in _extraBartAliasTable.replaceAll('\n', ',').split(',')) {
    final parts = pair.trim().split('|');
    if (parts.length == 2) map[parts[0]] = _bartByAbbr[parts[1]]!;
  }
  return map.entries.toList()
    ..sort((a, b) => b.key.length.compareTo(a.key.length));
}();

BartStation? resolveBartStation(String text) {
  final query = text.toLowerCase();
  for (final alias in bartStationAliases) {
    if (query.contains(alias.key)) return alias.value;
  }
  return null;
}

BartStation? bartStationForAbbr(String abbr) =>
    _bartByAbbr[abbr.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '')];
