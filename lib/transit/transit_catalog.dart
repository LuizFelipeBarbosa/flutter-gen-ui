import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:bayhop/transit/transit_itinerary_pager.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/widgets.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

CatalogWidgetBuilder _memo<T extends Widget>(T Function(JsonMap) parse) {
  final cache = Expando<T>();
  return (ctx) => cache[ctx.data] ??= parse(json_util.map(ctx.data));
}

Schema _obj(String f, {String? d, Map<String, Schema> x = const {}}) {
  final req = <String>[];
  final p = <String, Schema>{};
  for (final r in f.split(' ')) {
    if (r.isEmpty) continue;
    final t = r.startsWith('*') ? r.substring(1) : r;
    final c = t.split(':');
    if (r.startsWith('*')) req.add(c[0]);
    p[c[0]] = c.length == 1
        ? S.string()
        : switch (c[1]) {
            'i' => S.integer(),
            'n' => S.number(),
            'b' => S.boolean(),
            final e => S.string(enumValues: e.replaceAll('~', ' ').split('|')),
          };
  }
  return S.object(description: d, required: req, properties: {...p, ...x});
}

Schema _list(String f, [int? max, int min = 1]) =>
    S.list(items: _obj(f), minItems: min, maxItems: max);

CatalogItem _item(
  String name,
  CatalogWidgetBuilder builder,
  String d,
  String f,
  String ex, {
  Map<String, Schema> x = const {},
}) => CatalogItem(
  name: name,
  dataSchema: _obj(f, d: d, x: x),
  widgetBuilder: builder,
  exampleData: [for (final line in ex.split('\n')) () => line],
);

final List<CatalogItem> transitCatalogItems = [
  transitJourneyItem,
  transitItineraryItem,
  transitDeparturesItem,
  transitLiveDeparturesItem,
  transitExploreBranchItem,
  transitPlaceSearchItem,
  transitMapSpotlightItem,
  transitAlertItem,
  transitNoteItem,
  suggestedFollowUpsItem,
];

const _journeyF =
    'recommended:b tag *from *to *depart *arrive *duration:i *changes:i '
    'fare crowd:Quiet|Some~seats|Busy *legs';
final Map<String, Schema> _journeyX = {
  'legs': _list(
    '*type:ride|change|walk line from to station *mins:i stops:i '
    'lineColor lineLabel operatorName',
  ),
};
final Schema _modeOpt = _obj('*mins:i distanceMeters:i depart arrive');

final CatalogItem transitJourneyItem = _item(
  'TransitJourney',
  _memo(TransitJourneyCard.fromJson),
  'Trip option card (1-3, best first); not for saved itineraries.',
  _journeyF,
  '''
[{"id":"root","component":"TransitJourney","recommended":true,"tag":"Direct","from":"Downtown Berkeley","to":"SFO","depart":"9:08","arrive":"10:06","duration":58,"changes":0,"fare":"11.95","crowd":"Some seats","legs":[{"type":"ride","line":"bart-red","from":"Downtown Berkeley","to":"SFO","mins":58,"stops":18}]}]''',
  x: _journeyX,
);
final CatalogItem transitItineraryItem = _item(
  'TransitItinerary',
  _memo(TransitItineraryPager.fromJson),
  'Saved-itinerary swipeable trip card (one page per segment in order).',
  '*segments',
  '''
[{"id":"root","component":"TransitItinerary","segments":[{"index":1,"status":"available","from":"Current location","to":"Ferry Building","fromLat":37.87205,"fromLng":-122.26708,"toLat":37.79541,"toLng":-122.39375,"requestedDeparture":"2026-07-05 10:00","journey":{"recommended":true,"from":"Current location","to":"Ferry Building","depart":"10:04","arrive":"10:27","duration":23,"changes":0,"fare":"4.20","crowd":"Some seats","legs":[{"type":"walk","to":"Downtown Berkeley","mins":4},{"type":"ride","line":"bart-red","from":"Downtown Berkeley","to":"Embarcadero","mins":17,"stops":8},{"type":"walk","to":"Ferry Building","mins":2}]}},{"index":2,"status":"alternatives","from":"Ferry Building","to":"Tartine Bakery","fromLat":37.79541,"fromLng":-122.39375,"toLat":37.76132,"toLng":-122.42405,"requestedDeparture":"2026-07-05 11:30","note":"No transit route found; walk/drive are data-backed.","walk":{"mins":52,"distanceMeters":4100,"depart":"11:30","arrive":"12:22"},"drive":{"mins":14,"distanceMeters":5600,"depart":"11:30","arrive":"11:44"}},{"index":3,"status":"unavailable","from":"Tartine Bakery","to":"Muir Woods","note":"No usable transit times."}]}]''',
  x: {
    'segments': S.list(
      minItems: 1,
      items: _obj(
        'index:i *status:available|alternatives|unavailable *from *to '
        'fromLat:n fromLng:n toLat:n toLng:n requestedDeparture note',
        x: {
          'journey': _obj(_journeyF, x: _journeyX),
          'walk': _modeOpt,
          'drive': _modeOpt,
        },
      ),
    ),
  },
);
final CatalogItem transitDeparturesItem = _item(
  'TransitDepartures',
  _memo(TransitDeparturesCard.fromJson),
  'Planned or model-estimated departure board.',
  '*station live:b statusLabel *list',
  '''
[{"id":"root","component":"TransitDepartures","station":"Embarcadero","live":false,"list":[{"line":"bart-yellow","dest":"SFO / Millbrae","plat":"2","mins":2},{"line":"muni-n","dest":"Ocean Beach","mins":3}]}]''',
  x: {
    'list': _list(
      '*line *dest plat *mins:i live:b serviceTime serviceTimeKind '
      'timeStatusLabel lineLabel operatorName operatorId mode lineColor',
      8,
    ),
  },
);
final CatalogItem transitLiveDeparturesItem = _item(
  'TransitLiveDepartures',
  _memo(LiveTransitDeparturesBoard.fromJson),
  'Live departure board from BART/511 (Bay Area) or global/Transitland.',
  'source:bart|511|global stationName stationAbbr agency agencyName '
      'stopCode stopName lat:n lng:n radiusMeters:n lineFilter',
  '''
[{"id":"root","component":"TransitLiveDepartures","stationName":"Embarcadero","stationAbbr":"EMBR"}]
[{"id":"root","component":"TransitLiveDepartures","source":"511","agency":"SF","stopCode":"15184"}]
[{"id":"root","component":"TransitLiveDepartures","source":"global","stopName":"King's Cross St. Pancras","lat":51.5308,"lng":-0.1238}]''',
);
final CatalogItem transitExploreBranchItem = _item(
  'TransitExploreBranch',
  TransitExploreBranch.fromContext,
  'Tappable Explore handoff for destination/transfer/corridor.',
  '*title subtitle badge destination *query actionName:open_explore',
  '''
[{"id":"root","component":"TransitExploreBranch","title":"Explore near SFO","subtitle":"Food, coffee, and arrival-friendly ideas","badge":"Explore","destination":"SFO","query":"Explore places near SFO after arriving by BART","actionName":"open_explore"}]''',
);
final CatalogItem transitPlaceSearchItem = _item(
  'TransitPlaceSearch',
  TransitPlaceSearch.fromContext,
  'Google Places POI list near a stop/corridor; requires non-empty query.',
  '*title *query includedType latitude:n longitude:n '
      'radiusMeters:n maxResultCount:i',
  '''
[{"id":"root","component":"TransitPlaceSearch","title":"Coffee near arrival","query":"coffee near Downtown Berkeley BART","includedType":"cafe","maxResultCount":4}]''',
);
final CatalogItem transitMapSpotlightItem = mapSpotlightCatalogItem;
final CatalogItem transitAlertItem = _item(
  'TransitAlert',
  _memo(TransitAlertCard.fromJson),
  'Service status card for a transit line.',
  '*line *status:good|minor|major detail updated lineColor lineLabel',
  '''
[{"id":"root","component":"TransitAlert","line":"bart-yellow","status":"minor","detail":"About 10-minute delays while recovering."}]''',
);
final CatalogItem transitNoteItem = _item(
  'TransitNote',
  _memo(TransitNoteCard.fromJson),
  'Short note for fare, transfer, or warning fallback context.',
  '*text tone:neutral|warning',
  '''
[{"id":"root","component":"TransitNote","text":"Caltrain and BART charge separate fares. Tap Clipper."}]''',
);
final CatalogItem suggestedFollowUpsItem = _item(
  'SuggestedFollowUps',
  SuggestedFollowUps.fromContext,
  '2-4 self-contained follow-up queries (last component only).',
  '*suggestions',
  '''
[{"id":"root","component":"SuggestedFollowUps","suggestions":[{"label":"Leave after 6 pm","query":"Show BART trips from Embarcadero to Berkeley leaving after 6 pm today"},{"label":"Compare with ferry","query":"Compare transit trips from Embarcadero to Berkeley with ferry options today"}]}]''',
  x: {'suggestions': _list('*label *query', 4, 2)},
);

const String transitCatalogRules =
    '''
Prefer custom transit components over generic cards or text:
- Lead directly with the primary result card (TransitJourney, TransitItinerary, TransitLiveDepartures/TransitDepartures, TransitAlert, TransitNote).
- Use TransitExploreBranch after trip routes; use TransitPlaceSearch for nearby POIs (Always include a non-empty query; results with valid coordinates also render as Google Maps POI markers).
$mapSpotlightPromptRules
- Use ride legs with line "regional-bus" for buses. Walk legs are only true foot paths. Never add lineColor to bart-*, muni-*, or caltrain legs.
- Use TransitLiveDepartures with source "bart" (known abbr), "511" (agency + stopCode or exact agency + stopName; Muni 4th & King uses agency "SF", stopName "4th & King"), or source "global" (lat/lng outside Bay Area; omit stopName for near-me). Use TransitDepartures (live: false) when live cannot resolve.
- For saved-itinerary planner results, render exactly one TransitItinerary component copying every segments entry in order (coordinates, walk/drive, nested journeys); do not recompute arrive or duration, and do not render per-segment TransitJourney cards. If all segments are unavailable, render warning TransitNote cards only; Do not estimate fallback routes.
- Emit at most one SuggestedFollowUps as the last component when present (self-contained queries; drop before journeys near the 8-component cap).
Line ids: bart-yellow, bart-orange, bart-green, bart-blue, bart-red, bart-beige, muni-j, muni-k, muni-l, muni-m, muni-n, muni-t, caltrain, regional-bus, regional-rail, regional-ferry, regional-transit.''';
