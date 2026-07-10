import 'dart:convert';

import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:bayhop/transit/catalog_memo.dart';
import 'package:bayhop/transit/transit_itinerary_pager.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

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

Map<String, Schema> _journeyProperties() => {
  'recommended': S.boolean(
    description: 'True for the best option. Use on one journey at most.',
  ),
  'tag': S.string(
    description: 'Short label such as Fastest, Direct, Cheapest.',
  ),
  'from': S.string(description: 'Origin station or place.'),
  'to': S.string(description: 'Destination station or place.'),
  'depart': S.string(description: 'Departure clock time, H:MM or HH:MM.'),
  'arrive': S.string(description: 'Arrival clock time, H:MM or HH:MM.'),
  'duration': S.integer(description: 'Whole trip duration in minutes.'),
  'changes': S.integer(description: 'Number of transfers.'),
  'fare': S.string(
    description:
        'Fare amount. Bare numbers render with a leading dollar; outside '
        'the US include the local currency symbol, e.g. £2.80 or ¥210.',
  ),
  'crowd': S.string(
    description: 'Estimated crowding.',
    enumValues: ['Quiet', 'Some seats', 'Busy'],
  ),
  'legs': S.list(
    description: 'Ordered trip legs.',
    items: _legSchema,
    minItems: 1,
  ),
};

const List<String> _journeyRequired = [
  'from',
  'to',
  'depart',
  'arrive',
  'duration',
  'changes',
  'legs',
];

final Expando<TransitJourneyCard> _transitJourneyMemo = Expando();

final CatalogItem transitJourneyItem = CatalogItem(
  name: 'TransitJourney',
  dataSchema: S.object(
    description:
        'A trip option card with ride, change, and walk legs. Use one to '
        'three cards for trip planning, soonest or best first. Never use for '
        'saved-itinerary planner segments; those use one TransitItinerary.',
    properties: _journeyProperties(),
    required: _journeyRequired,
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitJourneyMemo,
      context.data,
      TransitJourneyCard.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitJourney',
        'recommended': true,
        'tag': 'Direct',
        'from': 'Downtown Berkeley',
        'to': 'SFO',
        'depart': '9:08',
        'arrive': '10:06',
        'duration': 58,
        'changes': 0,
        'fare': '11.95',
        'crowd': 'Some seats',
        'legs': [
          {
            'type': 'ride',
            'line': 'bart-red',
            'from': 'Downtown Berkeley',
            'to': 'SFO',
            'mins': 58,
            'stops': 18,
          },
        ],
      },
    ]),
  ],
);

final Schema _modeOptionSchema = S.object(
  description:
      'A planner-backed walk or drive time for a segment with no transit '
      'route. Copy exactly as supplied.',
  properties: {
    'mins': S.integer(description: 'Travel time in minutes.'),
    'distanceMeters': S.integer(description: 'Route distance in meters.'),
    'depart': S.string(description: 'Departure clock, H:MM.'),
    'arrive': S.string(description: 'Arrival clock, H:MM.'),
  },
  required: ['mins'],
);

final Schema _itinerarySegmentSchema = S.object(
  properties: {
    'index': S.integer(description: '1-based segment position.'),
    'status': S.string(
      description: 'Whether the planner routed this segment.',
      enumValues: ['available', 'alternatives', 'unavailable'],
    ),
    'from': S.string(description: 'Segment origin place name.'),
    'to': S.string(description: 'Segment destination place name.'),
    'fromLat': S.number(
      description:
          'Segment origin latitude; copy exactly — it powers the map '
          'route preview.',
    ),
    'fromLng': S.number(description: 'Segment origin longitude; copy exactly.'),
    'toLat': S.number(
      description: 'Segment destination latitude; copy exactly.',
    ),
    'toLng': S.number(
      description: 'Segment destination longitude; copy exactly.',
    ),
    'requestedDeparture': S.string(
      description: 'Requested departure, YYYY-MM-DD HH:MM.',
    ),
    'journey': S.object(
      description: 'The planner-backed journey for available segments.',
      properties: _journeyProperties(),
      required: _journeyRequired,
    ),
    'walk': _modeOptionSchema,
    'drive': _modeOptionSchema,
    'note': S.string(
      description:
          'Why the segment has no transit route, for alternatives '
          'and unavailable status.',
    ),
  },
  required: ['status', 'from', 'to'],
);

final Expando<TransitItineraryPager> _transitItineraryMemo = Expando();

final CatalogItem transitItineraryItem = CatalogItem(
  name: 'TransitItinerary',
  dataSchema: S.object(
    description:
        'The saved-itinerary trip card: one swipeable page per stop-to-stop '
        'segment. Use exactly one per saved-itinerary planner result and copy '
        'the supplied segments in order.',
    properties: {
      'segments': S.list(
        description: 'Ordered stop-to-stop segments of the saved itinerary.',
        items: _itinerarySegmentSchema,
        minItems: 1,
      ),
    },
    required: ['segments'],
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitItineraryMemo,
      context.data,
      TransitItineraryPager.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitItinerary',
        'segments': [
          {
            'index': 1,
            'status': 'available',
            'from': 'Current location',
            'to': 'Ferry Building',
            'fromLat': 37.87205,
            'fromLng': -122.26708,
            'toLat': 37.79541,
            'toLng': -122.39375,
            'requestedDeparture': '2026-07-05 10:00',
            'journey': {
              'recommended': true,
              'from': 'Current location',
              'to': 'Ferry Building',
              'depart': '10:04',
              'arrive': '10:27',
              'duration': 23,
              'changes': 0,
              'fare': '4.20',
              'crowd': 'Some seats',
              'legs': [
                {'type': 'walk', 'to': 'Downtown Berkeley', 'mins': 4},
                {
                  'type': 'ride',
                  'line': 'bart-red',
                  'from': 'Downtown Berkeley',
                  'to': 'Embarcadero',
                  'mins': 17,
                  'stops': 8,
                },
                {'type': 'walk', 'to': 'Ferry Building', 'mins': 2},
              ],
            },
          },
          {
            'index': 2,
            'status': 'alternatives',
            'from': 'Ferry Building',
            'to': 'Tartine Bakery',
            'fromLat': 37.79541,
            'fromLng': -122.39375,
            'toLat': 37.76132,
            'toLng': -122.42405,
            'requestedDeparture': '2026-07-05 11:30',
            'note':
                'No transit route was found for this hop; the walk and '
                'drive times are data-backed.',
            'walk': {
              'mins': 52,
              'distanceMeters': 4100,
              'depart': '11:30',
              'arrive': '12:22',
            },
            'drive': {
              'mins': 14,
              'distanceMeters': 5600,
              'depart': '11:30',
              'arrive': '11:44',
            },
          },
          {
            'index': 3,
            'status': 'unavailable',
            'from': 'Tartine Bakery',
            'to': 'Muir Woods',
            'note': 'Google Routes returned no usable transit times.',
          },
        ],
      },
    ]),
  ],
);

final Expando<TransitDeparturesCard> _transitDeparturesMemo = Expando();

final CatalogItem transitDeparturesItem = CatalogItem(
  name: 'TransitDepartures',
  dataSchema: S.object(
    description:
        'A departure board for planned or model-estimated train departures.',
    properties: {
      'station': S.string(description: 'Station name.'),
      'live': S.boolean(description: 'Whether these departures are live.'),
      'statusLabel': S.string(
        description: 'Optional board status chip, e.g. Expected or Planned.',
      ),
      'list': S.list(
        description: 'Departures sorted by soonest first.',
        items: _departureSchema,
        minItems: 1,
        maxItems: 8,
      ),
    },
    required: ['station', 'list'],
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitDeparturesMemo,
      context.data,
      TransitDeparturesCard.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitDepartures',
        'station': 'Embarcadero',
        'live': false,
        'list': [
          {
            'line': 'bart-yellow',
            'dest': 'SFO / Millbrae',
            'plat': '2',
            'mins': 2,
          },
          {
            'line': 'muni-n',
            'dest': 'Ocean Beach',
            'mins': 3,
          },
        ],
      },
    ]),
  ],
);

final Expando<LiveTransitDeparturesBoard> _transitLiveDeparturesMemo =
    Expando();

final CatalogItem transitLiveDeparturesItem = CatalogItem(
  name: 'TransitLiveDepartures',
  dataSchema: S.object(
    description:
        'A live departure board fetched from BART or 511 (SF Bay Area) or '
        'Transitland (any other city) for a known stop.',
    properties: {
      'source': S.string(
        description:
            'Live data source: bart or 511 in the SF Bay Area, global '
            '(Transitland) anywhere else in the world.',
        enumValues: ['bart', '511', 'global'],
      ),
      'stationName': S.string(description: 'Human-readable BART station name.'),
      'stationAbbr': S.string(
        description: 'Four-letter BART station abbreviation, e.g. EMBR.',
      ),
      'agency': S.string(
        description: '511 agency/operator id, e.g. SF, CT, AC, VT, SM, GG.',
      ),
      'agencyName': S.string(
        description: '511 agency/operator name when id is unknown.',
      ),
      'stopCode': S.string(description: '511 stop code.'),
      'stopName': S.string(
        description:
            'Stop or station name — never a city or neighborhood. For '
            'source global, set it only when the user names a specific '
            'station; omit it for near-me requests so the app picks the '
            'closest stop to lat/lng. For 511, the exact stop name when the '
            'stop code is unknown.',
      ),
      'lat': S.number(
        description:
            'Approximate stop latitude for the source global stop search.',
      ),
      'lng': S.number(
        description:
            'Approximate stop longitude for the source global stop search.',
      ),
      'radiusMeters': S.number(
        description:
            'Optional global search radius in meters, default 1000, max '
            '10000.',
      ),
      'lineFilter': S.string(description: 'Optional exact route or line name.'),
    },
    required: [],
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitLiveDeparturesMemo,
      context.data,
      LiveTransitDeparturesBoard.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitLiveDepartures',
        'stationName': 'Embarcadero',
        'stationAbbr': 'EMBR',
      },
    ]),
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitLiveDepartures',
        'source': '511',
        'agency': 'SF',
        'stopCode': '15184',
      },
    ]),
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitLiveDepartures',
        'source': 'global',
        'stopName': "King's Cross St. Pancras",
        'lat': 51.5308,
        'lng': -0.1238,
      },
    ]),
  ],
);

final CatalogItem transitExploreBranchItem = CatalogItem(
  name: 'TransitExploreBranch',
  dataSchema: S.object(
    description:
        'A tappable Explore handoff tied to a route destination, transfer '
        'station, or transit corridor.',
    properties: {
      'title': S.string(description: 'Short generated branch title.'),
      'subtitle': S.string(description: 'One-line context for the branch.'),
      'badge': S.string(description: 'Small category label.'),
      'destination': S.string(
        description: 'Destination, station, or corridor the branch references.',
      ),
      'query': S.string(
        description: 'Plain-language Explore request to send after tapping.',
      ),
      'actionName': S.string(
        description: 'Action name to dispatch.',
        enumValues: ['open_explore'],
      ),
    },
    required: ['title', 'query'],
  ),
  widgetBuilder: (context) {
    return TransitExploreBranch.fromContext(context);
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitExploreBranch',
        'title': 'Explore near SFO',
        'subtitle': 'Food, coffee, and arrival-friendly ideas',
        'badge': 'Explore',
        'destination': 'SFO',
        'query': 'Explore places near SFO after arriving by BART',
        'actionName': 'open_explore',
      },
    ]),
  ],
);

final CatalogItem transitPlaceSearchItem = CatalogItem(
  name: 'TransitPlaceSearch',
  dataSchema: S.object(
    description:
        'A Google Places-backed POI list for places near a route stop, '
        'destination, transfer, or saved itinerary area. Include a non-empty '
        'query for every search; latitude and longitude only bias the query. '
        'Coordinate-bearing results can also appear as Google Map markers.',
    properties: {
      'title': S.string(description: 'Search block title.'),
      'query': S.string(
        description:
            'Required text search query, e.g. coffee near Downtown Berkeley.',
      ),
      'includedType': S.string(
        description: 'Optional Google Places type, such as cafe or museum.',
      ),
      'latitude': S.number(description: 'Optional location bias latitude.'),
      'longitude': S.number(description: 'Optional location bias longitude.'),
      'radiusMeters': S.number(
        description: 'Optional bias/restriction radius in meters.',
      ),
      'maxResultCount': S.integer(
        description: 'Number of places to show, 1 to 8.',
      ),
    },
    required: ['title', 'query'],
  ),
  widgetBuilder: TransitPlaceSearch.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitPlaceSearch',
        'title': 'Coffee near arrival',
        'query': 'coffee near Downtown Berkeley BART',
        'includedType': 'cafe',
        'maxResultCount': 4,
      },
    ]),
  ],
);

final Schema _transitMapSpotlightConfidenceSchema = S.string(
  description: 'Whether this specific place is confidently grounded.',
  enumValues: ['grounded', 'estimated'],
);

final CatalogItem transitMapSpotlightItem = CatalogItem(
  name: 'MapSpotlight',
  dataSchema: S.object(
    description:
        'A curated map legend for specific recommended places. The app '
        'resolves every placeQuery through Google Places before mapping it.',
    properties: {
      'title': S.string(description: 'Card heading.'),
      'pins': S.list(
        description: 'One to eight specific places to show.',
        items: S.object(
          properties: {
            'label': S.string(description: 'Short display name for the pin.'),
            'placeQuery': S.string(
              description:
                  'Unique Google Places query containing the place name and '
                  'city.',
            ),
            'subtitle': S.string(description: 'Optional supporting detail.'),
            'confidence': _transitMapSpotlightConfidenceSchema,
          },
          required: ['label', 'placeQuery'],
        ),
        minItems: 1,
        maxItems: 8,
      ),
      'focusZoom': S.number(description: 'Optional map camera zoom level.'),
    },
    required: ['title', 'pins'],
  ),
  widgetBuilder: MapSpotlight.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'MapSpotlight',
        'title': 'Waterfront stops worth a look',
        'pins': [
          {
            'label': 'Ferry Building',
            'placeQuery': 'Ferry Building, San Francisco',
            'subtitle': 'Food hall and ferry views by Embarcadero BART.',
            'confidence': 'grounded',
          },
          {
            'label': 'Exploratorium',
            'placeQuery': 'Exploratorium, San Francisco',
          },
          {
            'label': 'Musée Mécanique',
            'placeQuery': 'Musée Mécanique, San Francisco',
            'confidence': 'estimated',
          },
        ],
      },
    ]),
  ],
);

final Expando<TransitAlertCard> _transitAlertMemo = Expando();

final CatalogItem transitAlertItem = CatalogItem(
  name: 'TransitAlert',
  dataSchema: S.object(
    description: 'A service status card for a BART, Muni, or Caltrain line.',
    properties: {
      'line': S.string(description: 'Exact line id.'),
      'status': S.string(
        description: 'Service status.',
        enumValues: ['good', 'minor', 'major'],
      ),
      'detail': S.string(description: 'Short plain-language status detail.'),
      'updated': S.string(
        description: 'Optional clock time the status was last checked, H:MM.',
      ),
    },
    required: ['line', 'status'],
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitAlertMemo,
      context.data,
      TransitAlertCard.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitAlert',
        'line': 'bart-yellow',
        'status': 'minor',
        'detail': 'About 10-minute delays while trains recover.',
      },
    ]),
  ],
);

final Expando<TransitNoteCard> _transitNoteMemo = Expando();

final CatalogItem transitNoteItem = CatalogItem(
  name: 'TransitNote',
  dataSchema: S.object(
    description: 'A short note for fare, transfer, or uncertainty context.',
    properties: {
      'text': S.string(description: 'Note text.'),
      'tone': S.string(
        description: 'Use warning for blocked live data or caution.',
        enumValues: ['neutral', 'warning'],
      ),
    },
    required: ['text'],
  ),
  widgetBuilder: (context) {
    return memoizedCard(
      _transitNoteMemo,
      context.data,
      TransitNoteCard.fromJson,
    );
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'TransitNote',
        'text':
            'Caltrain and BART charge separate fares. '
            'Tap Clipper for each leg.',
      },
    ]),
  ],
);

final Schema _suggestedFollowUpSchema = S.object(
  properties: {
    'label': S.string(description: 'Short follow-up chip text.'),
    'query': S.string(
      description:
          'Fully self-contained follow-up request that restates all transit '
          'context and does not rely on earlier conversation turns.',
    ),
  },
  required: ['label', 'query'],
);

final CatalogItem suggestedFollowUpsItem = CatalogItem(
  name: 'SuggestedFollowUps',
  dataSchema: S.object(
    description: 'Model-authored follow-up queries for the transit result.',
    properties: {
      'suggestions': S.list(
        description: 'Two to four self-contained follow-up queries.',
        items: _suggestedFollowUpSchema,
        minItems: 2,
        maxItems: 4,
      ),
    },
    required: ['suggestions'],
  ),
  widgetBuilder: SuggestedFollowUps.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'SuggestedFollowUps',
        'suggestions': [
          {
            'label': 'Leave after 6 pm',
            'query':
                'Show BART trips from Embarcadero to Berkeley leaving '
                'after 6 pm today',
          },
          {
            'label': 'Compare with ferry',
            'query':
                'Compare transit trips from Embarcadero to Berkeley with '
                'ferry options today',
          },
        ],
      },
    ]),
  ],
);

final Schema _legSchema = S.object(
  properties: {
    'type': S.string(enumValues: ['ride', 'change', 'walk']),
    'line': S.string(
      description:
          'Exact line id for ride legs. Omit for change and walk legs.',
    ),
    'from': S.string(description: 'Ride origin station, stop, or anchor.'),
    'to': S.string(description: 'Ride or walk destination station or anchor.'),
    'station': S.string(description: 'Transfer station for change legs.'),
    'mins': S.integer(description: 'Leg duration in minutes.'),
    'stops': S.integer(description: 'Ride stop count.'),
    'lineColor': S.string(
      description:
          'Optional official route color as 6 hex digits without #, e.g. '
          '0019A8. Only for regional-* ride legs outside the Bay Area; never '
          'for bart-*, muni-*, or caltrain legs.',
    ),
    'lineLabel': S.string(
      description:
          'Optional short route name for the line bullet, e.g. Victoria, '
          'U2, 38.',
    ),
    'operatorName': S.string(
      description: 'Optional operator name, e.g. Transport for London.',
    ),
  },
  required: ['type', 'mins'],
);

final Schema _departureSchema = S.object(
  properties: {
    'line': S.string(description: 'Exact line id.'),
    'dest': S.string(description: 'Train destination or terminus.'),
    'plat': S.string(description: 'Optional platform.'),
    'mins': S.integer(description: 'Minutes until departure.'),
    'live': S.boolean(description: 'Whether this entry is live.'),
    'serviceTime': S.string(
      description: 'Optional ISO 8601 absolute departure or arrival time.',
    ),
    'serviceTimeKind': S.string(
      description:
          'Optional source field for serviceTime, e.g. ExpectedDepartureTime.',
    ),
    'timeStatusLabel': S.string(
      description:
          'Optional time label, e.g. Expected, Scheduled, or BART estimate.',
    ),
    'lineLabel': S.string(description: 'Optional route label from live data.'),
    'operatorName': S.string(description: 'Optional operator name.'),
    'operatorId': S.string(description: 'Optional operator id.'),
    'mode': S.string(description: 'Optional transit mode.'),
    'lineColor': S.string(
      description:
          'Optional official route color as 6 hex digits without #. Only '
          'for regional-* lines outside the Bay Area.',
    ),
  },
  required: ['line', 'dest', 'mins'],
);

const String transitCatalogRules = '''
Prefer the custom Bay Area transit components over generic cards or text:
- Lead directly with the primary result card.
- Use TransitJourney for trip options.
- Use TransitExploreBranch after trip routes when there is useful destination,
  transfer-station, or route-corridor exploration context.
- Use TransitPlaceSearch for points of interest around a destination, saved
  itinerary stop, transfer station, or route corridor. Always include a
  non-empty query; latitude and longitude are optional search bias only.
  Results render as cards/lists, and Google Places results with valid
  coordinates are eligible for Google Maps POI markers.
- Use MapSpotlight when recommending two or more specific places worth seeing
  spatially, such as multiple stops, venues, or landmarks in one response.
- Use at most one MapSpotlight per response. Pin only places recommended or
  discussed in that response; never add unrelated places to reach a minimum.
- Every MapSpotlight placeQuery must uniquely identify its place by including
  both the place name and its city.
- Set a MapSpotlight pin's confidence to "estimated" when unsure the place
  exists; use "grounded" or omit confidence when confident.
- Use TransitJourney ride legs with line "regional-bus" for bus connections.
  Walk legs are only true foot paths, not bus placeholders.
- Use TransitLiveDepartures for live BART departure requests when you know the BART abbreviation.
- Use TransitLiveDepartures with source "511" for live non-BART departures only when you know a 511 agency plus stop code, or an exact agency and stop name.
- For Muni at 4th & King, use source "511", agency "SF", and stopName "4th & King".
- Outside the SF Bay Area, use TransitLiveDepartures with source "global"
  and lat/lng. When the user names a station, add its stopName and its
  approximate lat/lng from your knowledge; for near-me requests pass only
  the location snapshot's lat/lng and omit stopName — never pass a city
  name as stopName. The app finds the stop via Transitland and shows
  real-time departures where the agency publishes them, scheduled
  otherwise. Never use bart or 511 outside the Bay Area.
- Use TransitDepartures for planned estimates only when a live source cannot be resolved. Never fabricate live rows.
- Use TransitAlert for service status.
- Use TransitNote for brief extra context and warning fallbacks.
- For saved-itinerary planner-backed requests, render exactly one
  TransitItinerary component and copy the supplied component JSON exactly:
  every segments entry in order, including alternatives and unavailable note
  segments, each segment's fromLat/fromLng/toLat/toLng coordinates and its
  walk/drive option objects, and each nested journey's depart, arrive,
  duration, changes, fare, and ordered legs unchanged.
  Do not recompute arrive or duration from leg minutes, never invent or drop
  coordinates or walk/drive options, and
  do not render per-segment TransitJourney cards.
- If every saved-itinerary segment is unavailable (no journey and no walk or
  drive options), render warning TransitNote cards only and no
  TransitItinerary. Do not estimate fallback timing.
- Add at most one SuggestedFollowUps component per response, and only as the
  last component when present.
- Make every SuggestedFollowUps query a fully self-contained rewrite of the
  request. Do not use pronouns or references that depend on earlier turns.
- Near the 8-component cap, drop SuggestedFollowUps before dropping journey
  cards; journey cards are the primary result and take priority.

Line ids must be one of: bart-yellow, bart-orange, bart-green, bart-blue,
bart-red, bart-beige, muni-j, muni-k, muni-l, muni-m, muni-n, muni-t,
caltrain, regional-bus, regional-rail, regional-ferry, regional-transit.
Outside the SF Bay Area, still use the regional-* line ids, and add
lineLabel, operatorName, and the route's official lineColor hex to each ride
leg — the app renders real agency colors from those fields. Never add
lineColor to bart-*, muni-*, or caltrain legs; those are branded in-app.
''';
