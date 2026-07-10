import 'dart:convert';

import 'package:bayhop/explore/explore_context_widgets.dart';
import 'package:bayhop/explore/explore_experience_widgets.dart';
import 'package:bayhop/explore/explore_game_widgets.dart';
import 'package:bayhop/explore/explore_itinerary_edit_widgets.dart';
import 'package:bayhop/explore/explore_transit_widgets.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';

Catalog buildExploreCatalog({
  LocationCoordinate? Function()? routeOriginProvider,
}) => BasicCatalogItems.asCatalog().copyWith(
  newItems: [
    exploreHeroCardItem,
    contextChipRowItem,
    generatedExperienceCardItem,
    placeStoryCardItem,
    transitRoutePreviewItem(originProvider: routeOriginProvider),
    generatedItineraryTimelineItem,
    itineraryEditProposalItem,
    interactiveGameCardItem,
    contextInfoPanelItem,
    regenerationActionsItem,
    explorePlaceSearchItem,
    exploreMapSpotlightItem,
  ],
  systemPromptFragments: const [
    bayhopCatalogRules,
    _exploreCatalogPromptRules,
  ],
);

const String _exploreCatalogPromptRules = '''
Explore catalog rules:
- ExploreHeroCard opens overview responses; its contextLine is a draft the
  app overwrites with live weather and local time.
- GeneratedExperienceCard is the branching unit: query carries the follow-up
  request, actionName is open_experience for plans and open_place for a
  single destination. Always fill whyRecommended from the supplied context.
- PlaceStoryCard tells one destination's story; its placeQuery grounds the
  photo, rating, price, hours, and accessibility through Google Places.
- TransitRoutePreview states one hop; leave transfers, travelTimeLabel,
  walkingTimeLabel, fareLabel, and serviceAlerts as "unknown" - the app
  fills real values from Google Routes when it can. Give a fallbackNote.
- GeneratedItineraryTimeline previews ordered stops before saving; per-stop
  transitLegLabel stays "unknown" unless supplied. kind food/rest marks
  snack and break stops. Never auto-save; the user taps add actions.
- ItineraryEditProposal may reference only stop titles that appear literally in
  the supplied itinerary prompt context; never invent target stops. Emit at
  most one ItineraryEditProposal per response. Its summary must state why the
  change helps. It only proposes changes: nothing is applied until the user
  taps Apply.
- InteractiveGameCard checkpoints should be reachable by the city's transit
  and carry placeQuery when they are real places.
- ContextInfoPanel is the honesty panel: unknown facts stay "unknown", and
  sources lists where shown data came from.
- RegenerationActions instructions must be concrete rewrites of THIS result
  (cheaper, less walking, avoid transfers, add food, indoor, safer at
  night, more adventurous, replace a stop).
- ExplorePlaceSearch is for grounded venue browsing; coordinate-bearing
  results can also appear as map markers.
- Use MapSpotlight when recommending two or more specific places worth seeing
  spatially, such as multiple stops, venues, or landmarks in one response.
- Use at most one MapSpotlight per response. Pin only places recommended or
  discussed in that response; never add unrelated places to reach a minimum.
- Every MapSpotlight placeQuery must uniquely identify its place by including
  both the place name and its city.
- Set a MapSpotlight pin's confidence to "estimated" when unsure the place
  exists; use "grounded" or omit confidence when confident.
- placeQuery always includes the city name. There is no imageUrl field;
  photos come only from Google Places via placeQuery.
''';

final CatalogItem explorePlaceSearchItem = CatalogItem(
  name: 'ExplorePlaceSearch',
  dataSchema: S.object(
    description:
        'A Google Places-backed card list. Use for real venues and POIs. '
        'Coordinate-bearing results can also appear as Google Map markers.',
    properties: {
      'title': S.string(description: 'Search block title.'),
      'query': S.string(description: 'Text search query.'),
      'includedType': S.string(
        description: 'Optional Google Places type, such as cafe or museum.',
      ),
      'latitude': S.number(description: 'Optional location bias latitude.'),
      'longitude': S.number(description: 'Optional location bias longitude.'),
      'radiusMeters': S.number(
        description: 'Optional bias/restriction radius in meters.',
      ),
      'layout': S.string(
        description: 'Visual result layout. Default is list.',
        enumValues: ['list', 'carousel', 'mosaic'],
      ),
      'maxResultCount': S.integer(
        description: 'Number of places to show, 1 to 8.',
      ),
    },
    required: ['title'],
  ),
  widgetBuilder: (context) {
    return ExplorePlaceSearch.fromContext(context);
  },
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'ExplorePlaceSearch',
        'title': 'Coffee nearby',
        'query': 'coffee shops in the Mission San Francisco',
        'includedType': 'cafe',
        'layout': 'carousel',
        'maxResultCount': 4,
      },
    ]),
  ],
);

final Schema _exploreMapSpotlightConfidenceSchema = S.string(
  description: 'Whether this specific place is confidently grounded.',
  enumValues: ['grounded', 'estimated'],
);

final CatalogItem exploreMapSpotlightItem = CatalogItem(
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
            'confidence': _exploreMapSpotlightConfidenceSchema,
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
        'title': 'Lisbon viewpoints to compare',
        'pins': [
          {
            'label': 'Senhora do Monte',
            'placeQuery': 'Miradouro da Senhora do Monte, Lisbon',
            'subtitle': 'A broad hilltop panorama above Graça.',
            'confidence': 'grounded',
          },
          {
            'label': 'Santa Catarina',
            'placeQuery': 'Miradouro de Santa Catarina, Lisbon',
          },
          {
            'label': 'Miradouro da Graça',
            'placeQuery': 'Miradouro da Graça, Lisbon',
            'confidence': 'estimated',
          },
        ],
      },
    ]),
  ],
);

/// Shared confidence enum for grounded cards.
final Schema _confidenceSchema = S.string(
  description: 'How grounded the facts are.',
  enumValues: ['live', 'verified', 'estimated', 'unknown'],
);

final CatalogItem exploreHeroCardItem = CatalogItem(
  name: 'ExploreHeroCard',
  dataSchema: S.object(
    description: 'City hero: greeting, theme, live weather/time strip.',
    properties: {
      'city': S.string(description: 'City display name.'),
      'theme': S.string(description: 'One-sentence recommendation theme.'),
      'greeting': S.string(description: 'Short contextual greeting.'),
      'contextLine': S.string(
        description: 'Draft weather/time line; app overwrites with live data.',
      ),
      'badges': S.list(
        description: 'Up to four compact labels.',
        items: S.string(),
        maxItems: 4,
      ),
      'placeQuery': S.string(
        description: 'Google Places query for the header photo.',
      ),
    },
    required: ['city', 'theme'],
  ),
  widgetBuilder: ExploreHeroCard.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'ExploreHeroCard',
        'city': 'Lisbon',
        'theme': 'Tram-hop through miradouros before the rain returns.',
        'greeting': 'Boa tarde!',
        'badges': ['Rainy-ready', 'Tram 28'],
        'placeQuery': 'Miradouro da Senhora do Monte Lisbon',
      },
    ]),
  ],
);

final CatalogItem contextChipRowItem = CatalogItem(
  name: 'ContextChipRow',
  dataSchema: S.object(
    description: 'Tappable context descriptors for the current suggestions.',
    properties: {
      'chips': S.list(
        description: 'One to eight short chip labels.',
        items: S.string(),
        minItems: 1,
        maxItems: 8,
      ),
    },
    required: ['chips'],
  ),
  widgetBuilder: ContextChipRow.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'ContextChipRow',
        'chips': ['Rainy', 'Indoor', 'No Transfer', 'Cheap'],
      },
    ]),
  ],
);

final CatalogItem generatedExperienceCardItem = CatalogItem(
  name: 'GeneratedExperienceCard',
  dataSchema: S.object(
    description: 'Tappable experience suggestion with reasons and facts.',
    properties: {
      'title': S.string(description: 'Short experience title.'),
      'description': S.string(description: 'One to two concise sentences.'),
      'query': S.string(description: 'Request sent when the card is opened.'),
      'theme': S.string(description: 'Short theme label.'),
      'whyRecommended': S.string(
        description: 'Why this fits the user context now.',
      ),
      'durationLabel': S.string(description: 'Total duration, e.g. 2h 30m.'),
      'transitDifficulty': S.string(
        description: 'Transit difficulty.',
        enumValues: ['easy', 'moderate', 'hard', 'unknown'],
      ),
      'walkingLabel': S.string(description: 'Estimated walking, e.g. 1.5 km.'),
      'budgetLabel': S.string(description: r'Budget, e.g. Free, $, $$.'),
      'bestTime': S.string(description: 'Best time to go.'),
      'confidence': _confidenceSchema,
      'placeQuery': S.string(
        description: 'Google Places query for a representative photo.',
      ),
      'actionName': S.string(
        description: 'Tap action.',
        enumValues: ['open_experience', 'open_place'],
      ),
    },
    required: ['title', 'description', 'query'],
  ),
  widgetBuilder: GeneratedExperienceCard.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'GeneratedExperienceCard',
        'title': 'Alfama fado-and-tiles wander',
        'description': 'Azulejo lanes, a tiny fado bar, and a viewpoint.',
        'query': 'Build the Alfama fado and tiles experience',
        'theme': 'Hidden gems',
        'whyRecommended': 'Cozy indoor-heavy plan that fits the drizzle.',
        'durationLabel': '2h 30m',
        'transitDifficulty': 'easy',
        'walkingLabel': '1.2 km',
        'budgetLabel': 'unknown',
        'bestTime': 'late afternoon',
        'confidence': 'estimated',
        'placeQuery': 'Alfama Lisbon',
      },
    ]),
  ],
);

final CatalogItem placeStoryCardItem = CatalogItem(
  name: 'PlaceStoryCard',
  dataSchema: S.object(
    description: 'Rich story about one destination, Places-grounded.',
    properties: {
      'title': S.string(description: 'Place name.'),
      'placeQuery': S.string(description: 'Google Places query for grounding.'),
      'story': S.string(
        description: 'Description with cultural or historical context.',
      ),
      'whatToNotice': S.string(description: 'Details worth noticing.'),
      'whoWouldLikeIt': S.string(description: 'Who this place suits.'),
      'nearestStop': S.string(
        description: "Nearest transit stop, or 'unknown'.",
      ),
      'weatherFit': S.string(description: 'How current weather suits it.'),
      'nearbyPairings': S.list(
        description: 'Up to three nearby pairings.',
        items: S.string(),
        maxItems: 3,
      ),
      'budgetLabel': S.string(description: r'Budget, e.g. Free, $, $$.'),
      'confidence': _confidenceSchema,
    },
    required: ['title', 'placeQuery', 'story'],
  ),
  widgetBuilder: PlaceStoryCard.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'PlaceStoryCard',
        'title': 'LX Factory',
        'placeQuery': 'LX Factory Lisbon',
        'story':
            'A 19th-century fabric works reborn as studios, bookshops, and '
            'cafes under the bridge.',
        'whatToNotice': 'The Ler Devagar book wall and rooftop letters.',
        'whoWouldLikeIt': 'Design lovers and rainy-day browsers.',
        'nearestStop': 'unknown',
        'weatherFit': 'Mostly covered; good in drizzle.',
        'nearbyPairings': ['Pilar 7 Bridge Experience', 'Village Underground'],
        'confidence': 'estimated',
      },
    ]),
  ],
);

/// Builds the TransitRoutePreview item, threading the live origin coordinate
/// used for Google Routes grounding.
CatalogItem transitRoutePreviewItem({
  LocationCoordinate? Function()? originProvider,
}) {
  return CatalogItem(
    name: 'TransitRoutePreview',
    dataSchema: S.object(
      description: 'One transit hop preview; app fills live route facts.',
      properties: {
        'originLabel': S.string(description: 'Origin display label.'),
        'destinationLabel': S.string(description: 'Destination label.'),
        'destinationQuery': S.string(
          description: 'Google Places query resolving the destination.',
        ),
        'modes': S.list(
          description: 'Up to four mode hints, e.g. metro, walk.',
          items: S.string(),
          maxItems: 4,
        ),
        'transfers': S.string(description: "Transfers, or 'unknown'."),
        'travelTimeLabel': S.string(
          description: "Travel time, or 'unknown'.",
        ),
        'walkingTimeLabel': S.string(
          description: "Walking time, or 'unknown'.",
        ),
        'fareLabel': S.string(description: "Fare, or 'unknown'."),
        'serviceAlerts': S.string(
          description: "Known alerts, or 'unknown'.",
        ),
        'accessibilityNote': S.string(
          description: "Accessibility note, or 'unknown'.",
        ),
        'fallbackNote': S.string(
          description: 'Alternative route if this one fails.',
        ),
        'confidence': _confidenceSchema,
      },
      required: ['originLabel', 'destinationLabel'],
    ),
    widgetBuilder: (context) => TransitRoutePreview.fromContext(
      context,
      originProvider: originProvider,
    ),
    exampleData: [
      () => jsonEncode([
        {
          'id': 'root',
          'component': 'TransitRoutePreview',
          'originLabel': 'Rossio',
          'destinationLabel': 'LX Factory',
          'destinationQuery': 'LX Factory Lisbon',
          'modes': ['tram', 'walk'],
          'transfers': 'unknown',
          'travelTimeLabel': 'unknown',
          'fareLabel': 'unknown',
          'serviceAlerts': 'unknown',
          'fallbackNote': 'Bus 714 runs the same corridor.',
          'confidence': 'unknown',
        },
      ]),
    ],
  );
}

final CatalogItem generatedItineraryTimelineItem = CatalogItem(
  name: 'GeneratedItineraryTimeline',
  dataSchema: S.object(
    description: 'Ordered multi-stop plan with legs and save actions.',
    properties: {
      'title': S.string(description: 'Plan title.'),
      'summary': S.string(description: 'Short plan overview.'),
      'durationLabel': S.string(description: 'Total duration hint.'),
      'budgetLabel': S.string(description: r'Total budget, e.g. $-$$.'),
      'transitHint': S.string(description: 'Overall transit hint.'),
      'addAllLabel': S.string(description: 'Bulk add button label.'),
      'stops': S.list(
        description: 'Two to six ordered stops.',
        items: _timelineStopSchema,
        minItems: 2,
        maxItems: 6,
      ),
    },
    required: ['title', 'stops'],
  ),
  widgetBuilder: GeneratedItineraryTimeline.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'GeneratedItineraryTimeline',
        'title': 'Rainy Alfama afternoon',
        'summary': 'Tiles, fado, and pastries with minimal open-air walking.',
        'durationLabel': '3h',
        'budgetLabel': r'$-$$',
        'transitHint': 'Tram 28 + walking',
        'stops': [
          {
            'title': 'Museu do Aljube',
            'placeQuery': 'Museu do Aljube Lisbon',
            'category': 'Museum',
            'durationMinutes': 60,
            'transitLegLabel': 'unknown',
            'kind': 'stop',
          },
          {
            'title': 'Pastelaria Santo Antonio',
            'placeQuery': 'Pastelaria Santo Antonio Lisbon',
            'category': 'Bakery',
            'durationMinutes': 30,
            'transitLegLabel': 'unknown',
            'kind': 'food',
          },
        ],
      },
    ]),
  ],
);

final CatalogItem itineraryEditProposalItem = CatalogItem(
  name: 'ItineraryEditProposal',
  dataSchema: S.object(
    description: 'A user-confirmed proposal to edit the saved itinerary.',
    properties: {
      'summary': S.string(
        description:
            'Why these changes help, such as cutting backtracking or avoiding '
            'a transfer.',
      ),
      'operations': S.list(
        description: 'One to six proposed edits, evaluated in order.',
        items: S.object(
          properties: {
            'op': S.string(
              description: 'Edit operation.',
              enumValues: ['move', 'remove', 'replace'],
            ),
            'targetTitle': S.string(
              description:
                  'Must exactly match a stop title from the supplied itinerary '
                  'context.',
            ),
            'newIndex': S.integer(
              description:
                  '0-based target position in the current stop order; only '
                  'used for op=move.',
            ),
            'replacement': S.object(
              description: 'New stop fields; only used for op=replace.',
              properties: {
                'title': S.string(description: 'Replacement stop title.'),
                'placeQuery': S.string(
                  description: 'Google Places query for the replacement.',
                ),
                'category': S.string(
                  description: 'Replacement stop category.',
                ),
                'durationMinutes': S.integer(
                  description: 'Estimated minutes at the replacement stop.',
                ),
              },
              required: ['title'],
            ),
          },
          required: ['op', 'targetTitle'],
        ),
        minItems: 1,
        maxItems: 6,
      ),
    },
    required: ['summary', 'operations'],
  ),
  widgetBuilder: ItineraryEditProposal.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'ItineraryEditProposal',
        'summary':
            'This order cuts backtracking between Alfama and Baixa stops.',
        'operations': [
          {'op': 'move', 'targetTitle': 'LX Factory', 'newIndex': 0},
          {'op': 'remove', 'targetTitle': 'Time Out Market'},
          {
            'op': 'replace',
            'targetTitle': 'Elevador de Santa Justa',
            'replacement': {
              'title': 'Museu do Carmo',
              'placeQuery': 'Museu do Carmo Lisbon',
              'category': 'Museum',
              'durationMinutes': 60,
            },
          },
        ],
      },
    ]),
  ],
);

final CatalogItem interactiveGameCardItem = CatalogItem(
  name: 'InteractiveGameCard',
  dataSchema: S.object(
    description: 'Playable transit game with checkpoints and a reward.',
    properties: {
      'gameType': S.string(
        description: 'Game type.',
        enumValues: [
          'transit_bingo',
          'mystery_station',
          'route_roulette',
          'neighborhood_quest',
          'line_crawl',
          'trivia',
          'passport_challenge',
        ],
      ),
      'title': S.string(description: 'Game title.'),
      'description': S.string(description: 'One-sentence pitch.'),
      'rules': S.list(
        description: 'Up to five short rules.',
        items: S.string(),
        maxItems: 5,
      ),
      'checkpoints': S.list(
        description: 'Two to eight checkpoints.',
        items: _gameCheckpointSchema,
        minItems: 2,
        maxItems: 8,
      ),
      'reward': S.string(description: 'Badge or reward name.'),
      'estDurationLabel': S.string(description: 'Estimated play time.'),
    },
    required: ['gameType', 'title', 'checkpoints'],
  ),
  widgetBuilder: InteractiveGameCard.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'InteractiveGameCard',
        'gameType': 'line_crawl',
        'title': 'Tram 28 Line Crawl',
        'description': 'Ride the classic line and collect its landmarks.',
        'rules': ['Board at Martim Moniz.', 'Check off stops as you pass.'],
        'checkpoints': [
          {'label': 'Graca viewpoint', 'placeQuery': 'Miradouro da Graca'},
          {'label': 'Se Cathedral', 'placeQuery': 'Lisbon Cathedral'},
          {'label': 'Estrela Basilica', 'placeQuery': 'Estrela Basilica'},
        ],
        'reward': 'Tram Tamer badge',
        'estDurationLabel': '90 min',
      },
    ]),
  ],
);

final CatalogItem contextInfoPanelItem = CatalogItem(
  name: 'ContextInfoPanel',
  dataSchema: S.object(
    description: 'Trust panel: live conditions, caveats, data sources.',
    properties: {
      'weatherLabel': S.string(
        description: 'Draft weather; app overwrites with live data.',
      ),
      'localTimeLabel': S.string(
        description: 'Draft local time; app overwrites with live data.',
      ),
      'dayNote': S.string(description: 'Day-of-week note.'),
      'crowdNote': S.string(description: "Crowd note, or 'unknown'."),
      'safetyNote': S.string(description: "Safety note, or 'unknown'."),
      'accessibilityNote': S.string(
        description: "Accessibility note, or 'unknown'.",
      ),
      'sources': S.list(
        description: 'Data sources used.',
        items: S.string(
          enumValues: [
            'google_places',
            'google_routes',
            'open_meteo',
            'model_estimate',
          ],
        ),
        maxItems: 4,
      ),
      'tone': S.string(
        description: 'Use warning for caveats.',
        enumValues: ['info', 'warning'],
      ),
      'text': S.string(description: 'Optional short note text.'),
    },
  ),
  widgetBuilder: ContextInfoPanel.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'ContextInfoPanel',
        'dayNote': 'Sunday: many small shops close early.',
        'crowdNote': 'unknown',
        'safetyNote': 'unknown',
        'sources': ['open_meteo', 'model_estimate'],
        'tone': 'info',
      },
    ]),
  ],
);

final CatalogItem regenerationActionsItem = CatalogItem(
  name: 'RegenerationActions',
  dataSchema: S.object(
    description: 'Refinement chips regenerating the current result.',
    properties: {
      'actions': S.list(
        description: 'Two to eight refinement actions.',
        items: _regenerationActionSchema,
        minItems: 2,
        maxItems: 8,
      ),
    },
    required: ['actions'],
  ),
  widgetBuilder: RegenerationActions.fromContext,
  exampleData: [
    () => jsonEncode([
      {
        'id': 'root',
        'component': 'RegenerationActions',
        'actions': [
          {'label': 'Make it cheaper', 'instruction': 'Prefer free stops.'},
          {'label': 'Less walking', 'instruction': 'Cut walking distance.'},
        ],
      },
    ]),
  ],
);

final Schema _timelineStopSchema = S.object(
  properties: {
    'title': S.string(description: 'Concrete stop name.'),
    'placeQuery': S.string(description: 'Google Places query for this stop.'),
    'category': S.string(description: 'Stop category.'),
    'durationMinutes': S.integer(description: 'Estimated stop minutes.'),
    'transitLegLabel': S.string(
      description: "Leg to this stop, or 'unknown'.",
    ),
    'kind': S.string(
      description: 'Stop kind.',
      enumValues: ['stop', 'food', 'rest'],
    ),
    'notes': S.string(description: 'Optional short note.'),
  },
  required: ['title'],
);

final Schema _gameCheckpointSchema = S.object(
  properties: {
    'label': S.string(description: 'Checkpoint label.'),
    'hint': S.string(description: 'Optional hint.'),
    'placeQuery': S.string(description: 'Optional Places query.'),
  },
  required: ['label'],
);

final Schema _regenerationActionSchema = S.object(
  properties: {
    'label': S.string(description: 'Chip label.'),
    'instruction': S.string(description: 'Refinement instruction.'),
  },
  required: ['label', 'instruction'],
);
