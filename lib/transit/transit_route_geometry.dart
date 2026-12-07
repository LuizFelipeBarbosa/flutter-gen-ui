import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:flutter/material.dart';

MapRouteOverlay? buildTransitJourneyRouteOverlay(
  TransitJourney journey, {
  LocationCoordinate? currentLocation,
}) {
  final segments = <MapRouteSegment>[];
  final transfers = <MapRouteMarker>[];
  final firstRide = journey.firstRide;
  final lastRide = journey.lastRide;
  var cur = _routePoint(
    journey.from,
    lineId: firstRide?.line,
    currentLocation: currentLocation,
  );

  for (var i = 0; i < journey.legs.length; i++) {
    final leg = journey.legs[i];
    switch (leg.type) {
      case TransitLegType.ride:
        final from =
            _routePoint(
              leg.from,
              lineId: leg.line,
              currentLocation: currentLocation,
            ) ??
            cur;
        final to = _routePoint(
          leg.to,
          lineId: leg.line,
          currentLocation: currentLocation,
        );
        if (from != null && to != null) {
          final pts = _ridePoints(leg.line, from, to);
          if (pts.length > 1) {
            final line = leg.resolvedLine;
            segments.add(
              MapRouteSegment(
                points: pts,
                color: line.color,
                label: line.label,
              ),
            );
            cur = to;
          }
        }
      case TransitLegType.change:
        TransitLeg? nextRide;
        for (var j = i + 1; j < journey.legs.length; j++) {
          if (journey.legs[j].type == TransitLegType.ride) {
            nextRide = journey.legs[j];
            break;
          }
        }
        TransitLeg? prevRide;
        for (var j = i - 1; j >= 0; j--) {
          if (journey.legs[j].type == TransitLegType.ride) {
            prevRide = journey.legs[j];
            break;
          }
        }
        final pt = _routePoint(
          leg.station,
          lineId: prevRide?.line ?? nextRide?.line ?? firstRide?.line,
          currentLocation: currentLocation,
        );
        if (pt != null) {
          cur = pt;
          transfers.add(
            MapRouteMarker(
              coordinate: pt.coordinate,
              label: pt.label,
              kind: MapRouteMarkerKind.transfer,
              color: nextRide != null && nextRide.line.isNotEmpty
                  ? nextRide.resolvedLine.color
                  : BayHopRouteColors.transfer,
            ),
          );
        }
      case TransitLegType.walk:
        final fallbackLine = firstRide?.line ?? lastRide?.line;
        final from =
            cur ??
            _routePoint(
              leg.from.isEmpty ? journey.from : leg.from,
              lineId: fallbackLine,
              currentLocation: currentLocation,
            );
        final to = _routePoint(
          leg.to,
          lineId: fallbackLine,
          currentLocation: currentLocation,
        );
        if (from != null && to != null) {
          segments.add(
            MapRouteSegment(
              points: [from.coordinate, to.coordinate],
              color: BayHopRouteColors.walk,
              label: 'Walk',
              dashed: true,
            ),
          );
          cur = to;
        }
    }
  }
  if (segments.isEmpty) return null;

  final origin = _routePoint(
    journey.from,
    lineId: firstRide?.line,
    currentLocation: currentLocation,
  );
  final dest = _routePoint(
    journey.to,
    lineId: lastRide?.line,
    currentLocation: currentLocation,
  );
  Color endpointColor(TransitLeg? ride) => ride == null || ride.line.isEmpty
      ? BayHopRouteColors.walk
      : ride.resolvedLine.color;
  final originCoord = origin?.coordinate ?? segments.first.points.first;
  final destCoord = dest?.coordinate ?? segments.last.points.last;

  return MapRouteOverlay(
    id: transitJourneyOverlayId(journey),
    segments: segments,
    markers: [
      MapRouteMarker(
        coordinate: originCoord,
        label: origin?.isCurrentLocation ?? false
            ? 'Current location'
            : journey.from,
        kind: MapRouteMarkerKind.origin,
        color: endpointColor(firstRide),
      ),
      ...transfers,
      MapRouteMarker(
        coordinate: destCoord,
        label: dest?.label ?? journey.to,
        kind: MapRouteMarkerKind.destination,
        color: endpointColor(lastRide),
      ),
    ],
  );
}

BayAreaTransitStop? resolveTransitRouteStop(String text, {String? lineId}) {
  final query = _norm(text);
  if (query.isEmpty || _currentLocationNames.contains(query)) return null;

  final normalizedLine = lineId?.trim();
  if (_stopAliases[query] case final aliasId?) {
    final stop = bayAreaTransitStopsById[aliasId];
    if (stop != null &&
        (normalizedLine == null ||
            normalizedLine.isEmpty ||
            stop.lineIds.contains(normalizedLine))) {
      return stop;
    }
  }

  final exact = <BayAreaTransitStop>[];
  final partial = <BayAreaTransitStop>[];
  for (final stop in bayAreaTransitStops) {
    final name = _norm(stop.name);
    final id = _norm(stop.id);
    final abbr = _norm(stop.bartAbbr ?? '');
    if (query == name || query == id || query == abbr) {
      exact.add(stop);
    } else if (name.contains(query) || query.contains(name)) {
      partial.add(stop);
    }
  }
  final candidates = exact.isNotEmpty ? exact : partial;
  if (candidates.isEmpty) return null;
  if (normalizedLine != null && normalizedLine.isNotEmpty) {
    for (final stop in candidates) {
      if (stop.lineIds.contains(normalizedLine)) return stop;
    }
  }
  return candidates.first;
}

LocationCoordinate? transitRouteCoordinateFor(
  String text, {
  String? lineId,
  LocationCoordinate? currentLocation,
}) => _routePoint(
  text,
  lineId: lineId,
  currentLocation: currentLocation,
)?.coordinate;

String transitJourneyOverlayId(TransitJourney journey) {
  final legs = journey.legs
      .map(
        (l) =>
            '${l.type.name}:${l.line}:${l.from}:${l.to}:'
            '${l.station}:${l.minutes}',
      )
      .join('|');
  return 'transit:${journey.from}>${journey.to}:${journey.depart}:$legs';
}

_RoutePoint? _routePoint(
  String text, {
  required String? lineId,
  required LocationCoordinate? currentLocation,
}) {
  final query = _norm(text);
  if (query.isEmpty) return null;
  if (_currentLocationNames.contains(query)) {
    return currentLocation == null
        ? null
        : _RoutePoint(
            label: 'Current location',
            coordinate: currentLocation,
            isCurrentLocation: true,
          );
  }
  if (resolveTransitRouteStop(text, lineId: lineId) case final stop?) {
    return _RoutePoint(
      label: stop.name,
      coordinate: stop.coordinate,
      stop: stop,
    );
  }
  if (_anchorByAlias[query] case final anchor?) return anchor;
  for (final anchor in _anchors) {
    final label = _norm(anchor.label);
    if (query == label || label.contains(query) || query.contains(label)) {
      return anchor;
    }
  }
  return null;
}

List<LocationCoordinate> _ridePoints(
  String lineId,
  _RoutePoint from,
  _RoutePoint to,
) {
  final seq = lineStopSequences[lineId];
  final fId = from.stop?.id;
  final tId = to.stop?.id;
  if (seq == null || fId == null || tId == null) {
    return [from.coordinate, to.coordinate];
  }
  final fi = seq.indexOf(fId);
  final ti = seq.indexOf(tId);
  if (fi < 0 || ti < 0) return [from.coordinate, to.coordinate];
  final ids =
      (fi <= ti ? seq.sublist(fi, ti + 1) : seq.sublist(ti, fi + 1).reversed)
          .toList();
  final pts = <LocationCoordinate>[];
  for (var i = 0; i < ids.length; i++) {
    final stop = bayAreaTransitStopsById[ids[i]];
    if (stop == null) continue;
    pts.add(stop.coordinate);
    if (i + 1 < ids.length) {
      pts.addAll(_corridorWaypoints(ids[i], ids[i + 1]));
    }
  }
  return pts.length > 1 ? pts : [from.coordinate, to.coordinate];
}

List<LocationCoordinate> _corridorWaypoints(String a, String b) {
  final forward = _segmentWaypoints['$a>$b'];
  if (forward != null) return forward;
  final reverse = _segmentWaypoints['$b>$a'];
  if (reverse != null) return reverse.reversed.toList();
  return const [];
}

const Map<String, List<LocationCoordinate>> _segmentWaypoints = {
  // Muni N Judah curves along the Embarcadero waterfront instead of cutting
  // diagonally through Rincon Hill.
  'muni-4th-king>muni-embarcadero': [
    LocationCoordinate(latitude: 37.7795, longitude: -122.3885),
    LocationCoordinate(latitude: 37.7866, longitude: -122.3880),
    LocationCoordinate(latitude: 37.7924, longitude: -122.3924),
  ],
  // BART SFO-Millbrae runs via the San Bruno/Millbrae wye rather than cutting
  // directly across SFO runways.
  'bart-sfo>bart-millbrae': [
    LocationCoordinate(latitude: 37.6245, longitude: -122.4045),
    LocationCoordinate(latitude: 37.6140, longitude: -122.3988),
  ],
  // BART Green/Blue curve smoothly through the Oakland Wye between Lake
  // Merritt and West Oakland.
  'bart-lake-merritt>bart-west-oakland': [
    LocationCoordinate(latitude: 37.7995, longitude: -122.2775),
    LocationCoordinate(latitude: 37.8035, longitude: -122.2865),
  ],
};

String _norm(String value) => value
    .trim()
    .toLowerCase()
    .replaceAll('&', ' and ')
    .replaceAll(RegExp("['.]"), '')
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .replaceAll(RegExp(r'\b(station|stop|bart|muni|metro|caltrain)\b'), '')
    .replaceAll(RegExp(r'\bstreet\b'), 'st')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

class BayHopRouteColors {
  const BayHopRouteColors._();
  static const walk = Color(0xFF7C8997);
  static const transfer = Color(0xFF151A20);
}

class _RoutePoint {
  const _RoutePoint({
    required this.label,
    required this.coordinate,
    this.stop,
    this.isCurrentLocation = false,
  });

  final String label;
  final LocationCoordinate coordinate;
  final BayAreaTransitStop? stop;
  final bool isCurrentLocation;
}

const _currentLocationNames = {
  'here',
  'from here',
  'current location',
  'my location',
  'near me',
  'nearby',
};

const _anchorTable = '''
Salesforce Transit Center|37.7897|-122.3969|salesforce transit center,salesforce center,transbay terminal,sf transit center
Ferry Building|37.7955|-122.3937|ferry building,sf ferry building,san francisco ferry building
Fisherman's Wharf / Pier 39|37.8087|-122.4098|fishermans wharf,fisherman wharf,pier 39
Golden Gate Park / 9th & Irving|37.764|-122.4661|golden gate park,9th and irving,9th irving,ninth and irving,ninth irving
Dolores Park|37.7596|-122.4269|dolores park,mission dolores park
Presidio Transit Center|37.8|-122.455|presidio transit center,presidio
UC Berkeley|37.8719|-122.2585|uc berkeley,university of california berkeley,cal campus,berkeley campus
Stanford|37.4275|-122.1697|stanford,stanford university
San Jose Airport|37.3639|-121.9289|san jose airport,sjc,mineta san jose airport
Petaluma|38.2324|-122.6404|petaluma,downtown petaluma,petaluma transit mall
Santa Rosa|38.438|-122.7141|santa rosa,downtown santa rosa,santa rosa transit mall
San Rafael Transit Center|37.9718|-122.5228|san rafael,san rafael transit center
Sausalito|37.856|-122.4783|sausalito,sausalito ferry landing
Mill Valley|37.906|-122.5449|mill valley
Marin City|37.8685|-122.5091|marin city
Novato|38.1074|-122.5697|novato
Vallejo Ferry Terminal|38.0997|-122.2624|vallejo,vallejo ferry,vallejo ferry terminal
Napa|38.2975|-122.2869|napa,downtown napa
Sonoma|38.2919|-122.458|sonoma,sonoma plaza
''';

final ({List<_RoutePoint> list, Map<String, _RoutePoint> byAlias})
_anchorIndex = () {
  final list = <_RoutePoint>[];
  final map = <String, _RoutePoint>{};
  for (final row in _anchorTable.trim().split('\n')) {
    final p = row.split('|');
    final pt = _RoutePoint(
      label: p[0],
      coordinate: LocationCoordinate(
        latitude: double.parse(p[1]),
        longitude: double.parse(p[2]),
      ),
    );
    list.add(pt);
    for (final alias in p[3].split(',')) {
      map[alias] = pt;
    }
  }
  return (list: list, byAlias: map);
}();

List<_RoutePoint> get _anchors => _anchorIndex.list;
Map<String, _RoutePoint> get _anchorByAlias => _anchorIndex.byAlias;

const _stopAliasTable = '''
12th=bart-12th-st-oakland|12th oakland=bart-12th-st-oakland
19th=bart-19th-st-oakland|19th oakland=bart-19th-st-oakland
4th and king=sf-caltrain|4th king=sf-caltrain|sf 4th and king=sf-caltrain
sf=sf-caltrain|san francisco=sf-caltrain
san francisco 4th and king=sf-caltrain
south sf=caltrain-south-san-francisco|south san francisco=caltrain-south-san-francisco
sf airport=bart-sfo|san francisco airport=bart-sfo|san francisco international=bart-sfo
sfo=bart-sfo|oak=bart-oakland-airport|oak airport=bart-oakland-airport
oakland airport=bart-oakland-airport|oakland international=bart-oakland-airport
pittsburg center=bart-pittsburg-center|pctr=bart-pittsburg-center
berryessa=bart-berryessa|north san jose=bart-berryessa
dublin=bart-dublin-pleasanton|pleasanton=bart-dublin-pleasanton
west dublin=bart-west-dublin-pleasanton
west dublin pleasanton=bart-west-dublin-pleasanton
chinatown=muni-chinatown-rose-pak|chinatown rose pak=muni-chinatown-rose-pak
union square=muni-union-square-market-st|union square market st=muni-union-square-market-st
moscone=muni-yerba-buena-moscone|yerba buena=muni-yerba-buena-moscone
chase center=muni-chase-center|ucsf chase center=muni-chase-center
dolores park=muni-dolores-park|9th and irving=muni-9th-irving
golden gate park=muni-9th-irving|ocean beach=muni-ocean-beach
sfsu=muni-sfsu|sf state=muni-sfsu|stonestown=muni-stonestown|sf zoo=muni-sf-zoo
''';

final Map<String, String> _stopAliases = Map.unmodifiable({
  for (final pair in _stopAliasTable.trim().replaceAll('\n', '|').split('|'))
    if (pair.split('=') case [final k, final v]) k: v,
});

List<String> _prefixed(String prefix, String csv) => [
  for (final slug in csv.split(',')) '$prefix-$slug',
];

final List<String> _bartRichmond = _prefixed(
  'bart',
  'richmond,el-cerrito-del-norte,el-cerrito-plaza,north-berkeley,'
      'downtown-berkeley,ashby',
);
final List<String> _bartOakland = _prefixed(
  'bart',
  'macarthur,19th-st-oakland,12th-st-oakland',
);
final List<String> _bartSf = _prefixed(
  'bart',
  'west-oakland,embarcadero,montgomery,powell,civic-center,16th-st-mission,'
      '24th-st-mission,glen-park,balboa-park,daly-city',
);
final List<String> _bartPen = _prefixed(
  'bart',
  'colma,south-san-francisco,san-bruno,sfo,millbrae',
);
final List<String> _bartEastSouth = _prefixed(
  'bart',
  'lake-merritt,fruitvale,coliseum,san-leandro,bay-fair',
);
final List<String> _bartSouth = _prefixed(
  'bart',
  'hayward,south-hayward,union-city,fremont,warm-springs,milpitas,berryessa',
);
final List<String> _muniSubway = _prefixed(
  'muni',
  'embarcadero,montgomery,powell,civic-center,van-ness,church',
);
final List<String> _muniWest = [
  ..._muniSubway,
  ..._prefixed('muni', 'castro,forest-hill,west-portal'),
];

final Map<String, List<String>> lineStopSequences = Map.unmodifiable({
  'bart-red': [..._bartRichmond, ..._bartOakland, ..._bartSf, ..._bartPen],
  'bart-yellow': [
    ..._prefixed(
      'bart',
      'antioch,pittsburg-center,pittsburg-bay-point,north-concord,concord,'
          'pleasant-hill,walnut-creek,lafayette,orinda,rockridge',
    ),
    ..._bartOakland,
    ..._bartSf,
    ..._bartPen,
  ],
  'bart-orange': [
    ..._bartRichmond,
    ..._bartOakland,
    ..._bartEastSouth,
    ..._bartSouth,
  ],
  'bart-green': [
    ..._bartSouth.reversed,
    ..._bartEastSouth.reversed,
    ..._bartSf,
  ],
  'bart-blue': [
    ..._prefixed(
      'bart',
      'dublin-pleasanton,west-dublin-pleasanton,castro-valley',
    ),
    ..._bartEastSouth.reversed,
    ..._bartSf,
  ],
  'bart-beige': const ['bart-coliseum', 'bart-oakland-airport'],
  'muni-j': [
    ..._muniSubway,
    ..._prefixed('muni', 'dolores-park,24th-church,balboa-park-muni'),
  ],
  'muni-k': [..._muniWest, 'muni-balboa-park-muni'],
  'muni-l': [..._muniWest, 'muni-sf-zoo'],
  'muni-m': [
    ..._muniWest,
    ..._prefixed('muni', 'stonestown,sfsu,balboa-park-muni'),
  ],
  'muni-n': [
    'muni-4th-king',
    ..._muniSubway,
    ..._prefixed('muni', 'duboce-church,9th-irving,ocean-beach'),
  ],
  'muni-t': _prefixed(
    'muni',
    'chinatown-rose-pak,union-square-market-st,yerba-buena-moscone,'
        '4th-brannan,4th-king,chase-center,sunnydale',
  ),
  'caltrain': [
    for (final s in bayAreaTransitStops)
      if (s.mode == TransitStopMode.caltrain) s.id,
  ],
});
