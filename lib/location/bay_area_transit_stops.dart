import 'package:bayhop/location/location_point.dart';

enum TransitStopMode { bart, muniMetro, caltrain, ferry, bus, rail }

class BayAreaTransitStop {
  const BayAreaTransitStop({
    required this.id,
    required this.name,
    required this.operatorName,
    required this.mode,
    required this.coordinate,
    this.lineIds = const [],
    this.bartAbbr,
    this.stopCode,
  });

  final String id;
  final String name;
  final String operatorName;
  final TransitStopMode mode;
  final LocationCoordinate coordinate;
  final List<String> lineIds;
  final String? bartAbbr;
  final String? stopCode;

  String get modeLabel => switch (mode) {
    TransitStopMode.bart => 'BART',
    TransitStopMode.muniMetro => 'Muni Metro',
    TransitStopMode.caltrain => 'Caltrain',
    TransitStopMode.ferry => 'Ferry',
    TransitStopMode.bus => 'Bus',
    TransitStopMode.rail => 'Rail',
  };

  String get systemLabel {
    if (mode == TransitStopMode.bart) return 'BART';
    if (mode == TransitStopMode.muniMetro) return 'Muni Metro';
    return operatorName == modeLabel
        ? operatorName
        : '$operatorName $modeLabel';
  }

  String get promptLabel => '$name ($systemLabel)';
}

class NearestTransitStop {
  const NearestTransitStop({
    required this.stop,
    required this.distanceMeters,
  });

  final BayAreaTransitStop stop;
  final double distanceMeters;

  String get distanceLabel => formatDistanceMeters(distanceMeters);
}

const double nearestTransitStopMaxDistanceMeters = 3000;

NearestTransitStop? nearestBayAreaTransitStop(
  LocationCoordinate coordinate, {
  Iterable<BayAreaTransitStop>? stops,
  double maxDistanceMeters = nearestTransitStopMaxDistanceMeters,
}) {
  NearestTransitStop? nearest;
  for (final stop in stops ?? bayAreaTransitStops) {
    final distance = coordinate.distanceTo(stop.coordinate);
    if (!distance.isFinite || distance > maxDistanceMeters) continue;
    if (nearest == null || distance < nearest.distanceMeters) {
      nearest = NearestTransitStop(stop: stop, distanceMeters: distance);
    }
  }
  return nearest;
}

const _bartCodes = {
  'y': 'bart-yellow',
  'r': 'bart-red',
  'g': 'bart-green',
  'b': 'bart-blue',
  'o': 'bart-orange',
  'k': 'bart-beige',
};
const _muniCodes = {
  'j': 'muni-j',
  'k': 'muni-k',
  'l': 'muni-l',
  'm': 'muni-m',
  'n': 'muni-n',
  't': 'muni-t',
};

final List<BayAreaTransitStop> bayAreaTransitStops = List.unmodifiable([
  for (final raw in _stopTable.trim().split('\n')) _parseStop(raw),
]);

final Map<String, BayAreaTransitStop> bayAreaTransitStopsById =
    Map.unmodifiable({for (final s in bayAreaTransitStops) s.id: s});

BayAreaTransitStop _parseStop(String row) {
  final p = row.split('|');
  final kind = p[0];
  final slug = p[1];
  final name = p[2];
  final coord = LocationCoordinate(
    latitude: double.parse(p[3]),
    longitude: double.parse(p[4]),
  );
  if (kind == 'b') {
    return BayAreaTransitStop(
      id: 'bart-$slug',
      name: name,
      operatorName: 'BART',
      mode: TransitStopMode.bart,
      coordinate: coord,
      lineIds: [for (final c in p[5].split('')) _bartCodes[c]!],
      bartAbbr: p[6],
    );
  }
  if (kind == 'm') {
    return BayAreaTransitStop(
      id: 'muni-$slug',
      name: name,
      operatorName: 'Muni',
      mode: TransitStopMode.muniMetro,
      coordinate: coord,
      lineIds: [for (final c in p[5].split('')) _muniCodes[c]!],
    );
  }
  return BayAreaTransitStop(
    id: slug.startsWith('=') ? slug.substring(1) : 'caltrain-$slug',
    name: name,
    operatorName: 'Caltrain',
    mode: TransitStopMode.caltrain,
    coordinate: coord,
    lineIds: const ['caltrain'],
  );
}

const _stopTable = '''
b|embarcadero|Embarcadero|37.792874|-122.39702|yrgb|EMBR
b|montgomery|Montgomery St|37.789405|-122.401066|yrgb|MONT
b|powell|Powell St|37.784471|-122.407974|yrgb|POWL
b|civic-center|Civic Center|37.779528|-122.413756|yrgb|CIVC
b|16th-st-mission|16th St Mission|37.764847|-122.420042|yrgb|16TH
b|24th-st-mission|24th St Mission|37.752254|-122.418466|yrgb|24TH
b|glen-park|Glen Park|37.733064|-122.433817|yrgb|GLEN
b|balboa-park|Balboa Park|37.721981|-122.447414|yrgb|BALB
b|daly-city|Daly City|37.706121|-122.469081|yrgb|DALY
b|colma|Colma|37.684638|-122.466233|yr|COLM
b|south-san-francisco|South San Francisco|37.664245|-122.444044|yr|SSAN
b|san-bruno|San Bruno|37.637761|-122.416287|yr|SBRN
b|sfo|SFO|37.615966|-122.392409|yr|SFIA
b|millbrae|Millbrae|37.600271|-122.386702|yr|MLBR
b|west-oakland|West Oakland|37.804872|-122.29514|yrgb|WOAK
b|12th-st-oakland|12th St Oakland|37.803664|-122.271604|yro|12TH
b|19th-st-oakland|19th St Oakland|37.80835|-122.268602|yro|19TH
b|macarthur|MacArthur|37.829065|-122.26704|yro|MCAR
b|ashby|Ashby|37.852803|-122.270062|or|ASHB
b|downtown-berkeley|Downtown Berkeley|37.870104|-122.268133|or|DBRK
b|north-berkeley|North Berkeley|37.873967|-122.28344|or|NBRK
b|richmond|Richmond|37.936811|-122.353095|or|RICH
b|el-cerrito-del-norte|El Cerrito del Norte|37.925086|-122.317269|or|DELN
b|el-cerrito-plaza|El Cerrito Plaza|37.902632|-122.298904|or|PLZA
b|rockridge|Rockridge|37.844601|-122.251793|y|ROCK
b|orinda|Orinda|37.878427|-122.18374|y|ORIN
b|lafayette|Lafayette|37.893176|-122.12463|y|LAFY
b|walnut-creek|Walnut Creek|37.905522|-122.067527|y|WCRK
b|pleasant-hill|Pleasant Hill|37.928403|-122.056013|y|PHIL
b|concord|Concord|37.973745|-122.029095|y|CONC
b|north-concord|North Concord|38.003275|-122.024599|y|NCON
b|pittsburg-bay-point|Pittsburg/Bay Point|38.018914|-121.944208|y|PITT
b|pittsburg-center|Pittsburg Center|38.018227|-121.890178|y|PCTR
b|antioch|Antioch|37.995388|-121.78042|y|ANTC
b|lake-merritt|Lake Merritt|37.797484|-122.265609|ogb|LAKE
b|fruitvale|Fruitvale|37.774963|-122.224274|ogb|FTVL
b|coliseum|Coliseum|37.754006|-122.197273|ogbk|COLS
b|oakland-airport|Oakland Airport|37.713238|-122.212191|k|OAKL
b|san-leandro|San Leandro|37.721947|-122.160844|ogb|SANL
b|bay-fair|Bay Fair|37.697185|-122.126871|ogb|BAYF
b|hayward|Hayward|37.669723|-122.087018|og|HAYW
b|south-hayward|South Hayward|37.634375|-122.057189|og|SHAY
b|union-city|Union City|37.590746|-122.017282|og|UCTY
b|fremont|Fremont|37.557489|-121.97662|og|FRMT
b|warm-springs|Warm Springs|37.502171|-121.939313|og|WARM
b|milpitas|Milpitas|37.410277|-121.891081|og|MLPT
b|berryessa|Berryessa/North San Jose|37.368473|-121.874681|og|BERY
b|castro-valley|Castro Valley|37.690746|-122.075602|b|CAST
b|west-dublin-pleasanton|West Dublin/Pleasanton|37.699759|-121.928099|b|WDUB
b|dublin-pleasanton|Dublin/Pleasanton|37.701695|-121.899179|b|DUBL
m|4th-king|4th & King|37.77634|-122.39493|nt
m|embarcadero|Embarcadero|37.792874|-122.39702|jklmn
m|montgomery|Montgomery|37.789405|-122.401066|jklmn
m|powell|Powell|37.784471|-122.407974|jklmn
m|civic-center|Civic Center|37.779528|-122.413756|jklmn
m|van-ness|Van Ness|37.7752|-122.4192|jklmn
m|church|Church|37.76703|-122.42914|jklmn
m|castro|Castro|37.76268|-122.43567|klm
m|forest-hill|Forest Hill|37.74817|-122.45914|klm
m|west-portal|West Portal|37.74095|-122.46531|klm
m|chinatown-rose-pak|Chinatown-Rose Pak|37.7955|-122.4076|t
m|union-square-market-st|Union Square/Market St|37.7867|-122.4063|t
m|yerba-buena-moscone|Yerba Buena/Moscone|37.7834|-122.4017|t
m|4th-brannan|4th & Brannan|37.7785|-122.3977|t
m|chase-center|UCSF/Chase Center|37.7676|-122.3895|t
m|sunnydale|Sunnydale|37.7115|-122.4044|t
m|dolores-park|Dolores Park|37.7596|-122.4269|j
m|24th-church|24th & Church|37.7517|-122.4275|j
m|balboa-park-muni|Balboa Park|37.7216|-122.4475|jkm
m|duboce-church|Duboce & Church|37.7695|-122.4294|n
m|9th-irving|9th & Irving|37.7640|-122.4661|n
m|ocean-beach|Ocean Beach|37.7603|-122.5091|n
m|stonestown|Stonestown|37.7285|-122.4765|m
m|sfsu|SF State|37.7224|-122.4754|m
m|sf-zoo|SF Zoo|37.7347|-122.5028|l
c|=sf-caltrain|San Francisco Caltrain|37.77639|-122.39498
c|22nd-st|22nd St|37.7576|-122.39246
c|bayshore|Bayshore|37.70954|-122.4016
c|south-san-francisco|South San Francisco|37.65589|-122.40505
c|san-bruno|San Bruno|37.63113|-122.41109
c|millbrae|Millbrae Caltrain|37.59998|-122.38677
c|burlingame|Burlingame|37.57972|-122.3455
c|san-mateo|San Mateo|37.56814|-122.32399
c|hayward-park|Hayward Park|37.55293|-122.30956
c|hillsdale|Hillsdale|37.53771|-122.29729
c|belmont|Belmont|37.52039|-122.27582
c|san-carlos|San Carlos|37.50809|-122.26019
c|redwood-city|Redwood City|37.48578|-122.23175
c|menlo-park|Menlo Park|37.45482|-122.18219
c|palo-alto|Palo Alto|37.44333|-122.16472
c|california-ave|California Ave|37.42882|-122.14107
c|san-antonio|San Antonio|37.40727|-122.10712
c|mountain-view|Mountain View|37.39455|-122.07605
c|sunnyvale|Sunnyvale|37.3787|-122.0307
c|lawrence|Lawrence|37.3706|-121.9975
c|santa-clara|Santa Clara|37.3532|-121.9367
c|san-jose-diridon|San Jose Diridon|37.32984|-121.90221
c|tamien|Tamien|37.31173|-121.88394
''';
