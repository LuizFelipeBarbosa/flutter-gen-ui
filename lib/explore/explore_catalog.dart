import 'package:bayhop/explore/explore_context_widgets.dart';
import 'package:bayhop/explore/explore_experience_widgets.dart';
import 'package:bayhop/explore/explore_game_widgets.dart';
import 'package:bayhop/explore/explore_itinerary_edit_widgets.dart';
import 'package:bayhop/explore/explore_transit_widgets.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/genui/creative_catalog_widgets.dart';
import 'package:bayhop/genui_basic_catalog.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

typedef _M = Map<String, Schema>;
Catalog buildExploreCatalog({
  LocationCoordinate? Function()? routeOriginProvider,
}) => buildBayHopBaseCatalog(
  customItems: [
    ..._items.take(4),
    transitRoutePreviewItem(originProvider: routeOriginProvider),
    ..._items.skip(4),
    exploreMapSpotlightItem,
    ...creativeCatalogItems,
  ],
  systemPromptFragments: const [
    bayhopCatalogRules,
    _rules,
    mapSpotlightPromptRules,
    creativeCatalogRules,
  ],
);

const String _rules = '''
Explore catalog rules:
- ExploreHeroCard opens overview responses; contextLine is overwritten with live weather and local time.
- GeneratedExperienceCard branches via query (open_experience for plans, open_place for one place). Always fill whyRecommended from the supplied context.
- PlaceStoryCard tells one destination's story; placeQuery grounds photo, rating, price, hours, and accessibility via Google Places.
- TransitRoutePreview states one hop; leave transfers, travelTimeLabel, walkingTimeLabel, fareLabel, and serviceAlerts as "unknown" (app fills from Google Routes) unless supplied by a tool call. Include fallbackNote.
- GeneratedItineraryTimeline previews ordered stops; keep per-stop transitLegLabel "unknown" unless supplied. kind food/rest marks snack/break stops. Never auto-save.
- ItineraryEditProposal may reference only stop titles that appear literally in the itinerary context; never invent target stops. Emit at most one ItineraryEditProposal per response; state why in summary; nothing is applied until the user taps Apply.
- InteractiveGameCard supports format-native gameplay:
  * transit_bingo: pass exactly 9 checkpoints for a live 3x3 bingo grid (or 4 for 2x2).
  * trivia: pass 3-5 questions (question, 2-4 choices, correctIndex, explanation) for instant client-side quiz scoring.
  * mystery_station / route_roulette: pass 3-4 progressive clues plus optional answer for tap-to-reveal clues.
  * Checkpoints should be transit-reachable with placeQuery for real places.
- ContextInfoPanel: unknown facts stay "unknown"; sources lists data origins.
- RegenerationActions instructions must be concrete rewrites of THIS result.
- ExplorePlaceSearch is for grounded venue browsing; coordinate-bearing results also appear as map markers.
- placeQuery always includes the city name. Never invent image URLs; photos come only from Google Places via placeQuery.
''';

const List<String> _cVals = ['live', 'verified', 'estimated', 'unknown'];
final Schema _conf = S.string(enumValues: _cVals);
Schema _l(Schema items, int max, [int? min]) =>
    S.list(items: items, minItems: min, maxItems: max);
Schema _lo(String s, int max, [int min = 2, _M p = const {}]) =>
    _l(_obj(s, p: p), max, min);
Schema _obj(String spec, {_M p = const {}, String? d}) {
  final (props, req) = (<String, Schema>{...p}, <String>[]);
  final re = RegExp(r'^(\w+)(?:\(([^)]+)\))?(?:\[(\d*)\.\.(\d+)\])?([#%@])?$');
  for (var t in spec.split(RegExp(r'\s+')).where((x) => x.isNotEmpty)) {
    final r = t.endsWith('!');
    if (r) t = t.substring(0, t.length - 1);
    final m = re.firstMatch(t)!;
    var sc = switch ((m[2], m[5])) {
      (final e?, _) => S.string(enumValues: e.split(',')),
      (_, '#') => S.number(),
      (_, '%') => S.integer(),
      (_, '@') => _conf,
      _ => S.string(),
    };
    if (m[4] != null) {
      sc = _l(sc, int.parse(m[4]!), m[3]!.isEmpty ? null : int.parse(m[3]!));
    }
    if (r) req.add(m[1]!);
    props.putIfAbsent(m[1]!, () => sc);
  }
  final rq = req.isEmpty ? null : req;
  return S.object(description: d, properties: props, required: rq);
}

final List<String> _defs =
    r'''
ExploreHeroCard|city! theme! greeting contextLine badges[..4] placeQuery|City hero: greeting, theme, live weather/time strip.|[{"id":"root","component":"ExploreHeroCard","city":"Lisbon","theme":"Tram-hop through miradouros before the rain returns.","greeting":"Boa tarde!","badges":["Rainy-ready","Tram 28"],"placeQuery":"Miradouro da Senhora do Monte Lisbon"}]
ContextChipRow|chips[1..8]!|Tappable context descriptors.|[{"id":"root","component":"ContextChipRow","chips":["Rainy","Indoor","No Transfer","Cheap"]}]
GeneratedExperienceCard|title! description! query! theme whyRecommended durationLabel transitDifficulty(easy,moderate,hard,unknown) walkingLabel budgetLabel bestTime confidence@ placeQuery actionName(open_experience,open_place)|Tappable experience suggestion with reasons and facts.|[{"id":"root","component":"GeneratedExperienceCard","title":"Alfama fado-and-tiles wander","description":"Azulejo lanes, a tiny fado bar, and a viewpoint.","query":"Build the Alfama fado and tiles experience","theme":"Hidden gems","whyRecommended":"Cozy indoor-heavy plan.","durationLabel":"2h 30m","transitDifficulty":"easy","walkingLabel":"1.2 km","budgetLabel":"unknown","bestTime":"late afternoon","confidence":"estimated","placeQuery":"Alfama Lisbon"}]
PlaceStoryCard|title! placeQuery! story! whatToNotice whoWouldLikeIt nearestStop weatherFit nearbyPairings[..3] budgetLabel confidence@|Rich story about one destination, Places-grounded.|[{"id":"root","component":"PlaceStoryCard","title":"LX Factory","placeQuery":"LX Factory Lisbon","story":"A 19th-century fabric works reborn as studios and cafes.","whatToNotice":"The Ler Devagar book wall.","whoWouldLikeIt":"Design lovers and rainy-day browsers.","nearestStop":"unknown","weatherFit":"Mostly covered.","nearbyPairings":["Pilar 7","Village Underground"],"confidence":"estimated"}]
TransitRoutePreview|originLabel! destinationLabel! destinationQuery modes[..4] transfers travelTimeLabel walkingTimeLabel fareLabel serviceAlerts accessibilityNote fallbackNote confidence@|One transit hop preview; app fills live route facts.|[{"id":"root","component":"TransitRoutePreview","originLabel":"Rossio","destinationLabel":"LX Factory","destinationQuery":"LX Factory Lisbon","modes":["tram","walk"],"transfers":"unknown","travelTimeLabel":"unknown","fareLabel":"unknown","serviceAlerts":"unknown","fallbackNote":"Bus 714 runs the same corridor.","confidence":"unknown"}]
GeneratedItineraryTimeline|title! summary durationLabel budgetLabel transitHint addAllLabel stops!|Ordered multi-stop plan with legs and save actions.|[{"id":"root","component":"GeneratedItineraryTimeline","title":"Rainy Alfama afternoon","summary":"Tiles and pastries.","durationLabel":"3h","budgetLabel":"$-$$","transitHint":"Tram 28 + walking","stops":[{"title":"Museu do Aljube","placeQuery":"Museu do Aljube Lisbon","category":"Museum","durationMinutes":60,"transitLegLabel":"unknown","kind":"stop"},{"title":"Pastelaria Santo Antonio","placeQuery":"Pastelaria Santo Antonio Lisbon","category":"Bakery","durationMinutes":30,"transitLegLabel":"unknown","kind":"food"}]}]
ItineraryEditProposal|summary! operations!|User-confirmed proposal to edit the saved itinerary.|[{"id":"root","component":"ItineraryEditProposal","summary":"Cuts backtracking between Alfama and Baixa.","operations":[{"op":"move","targetTitle":"LX Factory","newIndex":0},{"op":"remove","targetTitle":"Time Out Market"},{"op":"replace","targetTitle":"Elevador de Santa Justa","replacement":{"title":"Museu do Carmo","placeQuery":"Museu do Carmo Lisbon","category":"Museum","durationMinutes":60}}]}]
InteractiveGameCard|gameType(transit_bingo,mystery_station,route_roulette,neighborhood_quest,line_crawl,trivia,passport_challenge)! title! description rules[..5] clues[..5] answer checkpoints! reward estDurationLabel|Playable transit game (3x3 bingo grid, instant-scoring trivia, progressive clue revealer, or checkpoint crawl).|[{"id":"root","component":"InteractiveGameCard","gameType":"line_crawl","title":"Tram 28 Line Crawl","description":"Ride the classic line and collect landmarks.","rules":["Board at Martim Moniz.","Check off stops as you pass."],"checkpoints":[{"label":"Graca viewpoint","placeQuery":"Miradouro da Graca"},{"label":"Se Cathedral","placeQuery":"Lisbon Cathedral"}],"reward":"Tram Tamer badge","estDurationLabel":"90 min"}]
ContextInfoPanel|weatherLabel localTimeLabel dayNote crowdNote safetyNote accessibilityNote sources(google_places,google_routes,open_meteo,model_estimate)[..4] tone(info,warning) text|Trust panel: live conditions, caveats, data sources.|[{"id":"root","component":"ContextInfoPanel","dayNote":"Sunday: many small shops close early.","crowdNote":"unknown","safetyNote":"unknown","sources":["open_meteo","model_estimate"],"tone":"info"}]
RegenerationActions|actions!|Refinement chips regenerating the current result.|[{"id":"root","component":"RegenerationActions","actions":[{"label":"Make it cheaper","instruction":"Prefer free stops."},{"label":"Less walking","instruction":"Cut walking distance."}]}]
ExplorePlaceSearch|title! query includedType latitude# longitude# radiusMeters# layout(list,carousel,mosaic) maxResultCount%|Google Places-backed card list; coordinate-bearing results also appear as Google Map markers.|[{"id":"root","component":"ExplorePlaceSearch","title":"Coffee nearby","query":"coffee shops in the Mission San Francisco","includedType":"cafe","layout":"carousel","maxResultCount":4}]'''
        .split('\n');

CatalogItem _ci(CatalogWidgetBuilder b, int i, [_M p = const {}]) {
  final s = _defs[i].split('|');
  return CatalogItem(
    name: s[0],
    dataSchema: _obj(s[1], p: p, d: s[2]),
    widgetBuilder: b,
    exampleData: [() => s[3]],
  );
}

const String _stopSpec = '''
title! placeQuery category durationMinutes% transitLegLabel kind(stop,food,rest) notes''';
const String _opSpec = 'op(move,remove,replace)! targetTitle! newIndex%';
final Schema _repS = _obj('title! placeQuery category durationMinutes%');
final _M _ops = {
  'operations': _lo(_opSpec, 6, 1, {'replacement': _repS}),
};
final _M _gameExtra = {
  'checkpoints': _lo('label! hint placeQuery', 9, 1),
  'questions': _lo(
    'question! choices[2..4]! correctIndex%! explanation',
    5,
    1,
  ),
};
final _M _acts = {'actions': _lo('label! instruction!', 8)};
final List<CatalogItem> _items = [
  _ci(ExploreHeroCard.fromContext, 0),
  _ci(ContextChipRow.fromContext, 1),
  _ci(GeneratedExperienceCard.fromContext, 2),
  _ci(PlaceStoryCard.fromContext, 3),
  _ci(GeneratedItineraryTimeline.fromContext, 5, {'stops': _lo(_stopSpec, 6)}),
  _ci(ItineraryEditProposal.fromContext, 6, _ops),
  _ci(InteractiveGameCard.fromContext, 7, _gameExtra),
  _ci(ContextInfoPanel.fromContext, 8),
  _ci(RegenerationActions.fromContext, 9, _acts),
  _ci(ExplorePlaceSearch.fromContext, 10),
];
final CatalogItem exploreHeroCardItem = _items[0];
final CatalogItem contextChipRowItem = _items[1];
final CatalogItem generatedExperienceCardItem = _items[2];
final CatalogItem placeStoryCardItem = _items[3];
CatalogItem transitRoutePreviewItem({
  LocationCoordinate? Function()? originProvider,
}) => _ci(
  (c) => TransitRoutePreview.fromContext(c, originProvider: originProvider),
  4,
);
final CatalogItem generatedItineraryTimelineItem = _items[4];
final CatalogItem itineraryEditProposalItem = _items[5];
final CatalogItem interactiveGameCardItem = _items[6];
final CatalogItem contextInfoPanelItem = _items[7];
final CatalogItem regenerationActionsItem = _items[8];
final CatalogItem explorePlaceSearchItem = _items[9];
final CatalogItem exploreMapSpotlightItem = mapSpotlightCatalogItem;
