import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_experience_widgets.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExploreHeroCard', () {
    testWidgets(
      'renders city, theme, greeting, badges, and the model contextLine '
      'without a live scope',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: ExploreHeroCard(
                    city: 'Oakland',
                    theme: 'A playful lakeside afternoon',
                    greeting: 'Good afternoon',
                    contextLine: 'Model drafted context',
                    badges: ['Family friendly', 'Free'],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Oakland'), findsOneWidget);
        expect(find.text('A playful lakeside afternoon'), findsOneWidget);
        expect(find.text('Good afternoon'), findsOneWidget);
        expect(find.text('Family friendly'), findsOneWidget);
        expect(find.text('Free'), findsOneWidget);
        expect(find.text('Model drafted context'), findsOneWidget);
        expect(find.byIcon(Icons.travel_explore_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'live weather and local time overwrite the model contextLine',
      (tester) async {
        final harness = _ContextHarness(city: _tokyo);
        addTearDown(harness.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ExploreContextScope(
                  controller: harness.controller,
                  child: const SizedBox(
                    width: 400,
                    child: ExploreHeroCard(
                      city: 'Tokyo',
                      theme: 'A neon night out',
                      contextLine: 'Model drafted context',
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('18C rain · Sat 07:30'), findsOneWidget);
        expect(find.text('Model drafted context'), findsNothing);
      },
    );

    testWidgets('uses a Google Places photo for placeQuery', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: ExploreHeroCard(
                city: 'San Francisco',
                theme: 'A foggy morning stroll',
                placeQuery: 'Photo Place San Francisco',
                client: _PhotoPlacesClient(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final image = tester.widget<Image>(imageFinder);
      // Decode-sized images wrap their provider in a ResizeImage.
      final provider = (image.image as ResizeImage).imageProvider;
      expect(provider, isA<NetworkImage>());
      expect((provider as NetworkImage).url, contains('maxWidthPx=1200'));
    });
  });

  group('GeneratedExperienceCard', () {
    testWidgets('renders required and optional fields', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 400,
                child: GeneratedExperienceCard(
                  title: 'Ferry Building crawl',
                  description: 'Snack your way down the waterfront market.',
                  query: 'Plan a Ferry Building food crawl',
                  theme: 'Food crawl',
                  whyRecommended: 'You liked casual bites near the water.',
                  durationLabel: '2-3 hrs',
                  transitDifficulty: 'easy',
                  walkingLabel: 'Flat, 1.2 mi',
                  budgetLabel: r'$$',
                  bestTime: 'Weekday mornings',
                  onAction: (_, _) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('Ferry Building crawl'), findsOneWidget);
      expect(find.text('Food crawl'), findsOneWidget);
      expect(
        find.text('Snack your way down the waterfront market.'),
        findsOneWidget,
      );
      expect(
        find.text('You liked casual bites near the water.'),
        findsOneWidget,
      );
      expect(find.text('2-3 hrs'), findsOneWidget);
      expect(find.text('Easy'), findsOneWidget);
      expect(find.text('Flat, 1.2 mi'), findsOneWidget);
      expect(find.text(r'$$'), findsOneWidget);
      expect(find.text('Weekday mornings'), findsOneWidget);
      expect(find.text('Estimated'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
      expect(find.byIcon(Icons.tram_rounded), findsOneWidget);
      expect(find.byIcon(Icons.directions_walk_rounded), findsOneWidget);
      expect(find.byIcon(Icons.payments_rounded), findsOneWidget);
      expect(find.byIcon(Icons.access_time_rounded), findsOneWidget);
      expect(find.byIcon(Icons.auto_awesome_rounded), findsOneWidget);
    });

    testWidgets(
      'an unknown transitDifficulty renders a muted Unknown value',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: GeneratedExperienceCard(
                    title: 'Mystery walk',
                    description: 'A short loop with an uncertain grade.',
                    query: 'Plan a mystery walk',
                    transitDifficulty: 'unknown',
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Unknown'), findsOneWidget);
      },
    );

    testWidgets(
      'tapping the card dispatches the expected action context',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: GeneratedExperienceCard(
                    title: 'Ferry Building crawl',
                    description: 'Snack your way down the waterfront market.',
                    query: 'Plan a Ferry Building food crawl',
                    theme: 'Food crawl',
                    whyRecommended: 'You liked casual bites near the water.',
                    onAction: (name, context) => events.add((name, context)),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.text('Ferry Building crawl'));
        await tester.pump();

        expect(events, hasLength(1));
        final (name, context) = events.single;
        expect(name, 'open_experience');
        expect(context['title'], 'Ferry Building crawl');
        expect(context['query'], 'Plan a Ferry Building food crawl');
        expect(context['theme'], 'Food crawl');
        expect(
          context['whyRecommended'],
          'You liked casual bites near the water.',
        );
        expect(context.containsKey('placeQuery'), isFalse);
        expect(context.containsKey('place'), isFalse);
        expect(context.containsKey('description'), isFalse);
      },
    );

    testWidgets(
      'save and share buttons dispatch their own actions',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: GeneratedExperienceCard(
                    title: 'Ferry Building crawl',
                    description: 'Snack your way down the waterfront market.',
                    query: 'Plan a Ferry Building food crawl',
                    onAction: (name, context) => events.add((name, context)),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        await tester.tap(find.byTooltip('Save to itinerary'));
        await tester.tap(find.byTooltip('Share'));
        await tester.pump();

        expect(events, hasLength(2));
        expect(events[0].$1, 'save_experience');
        expect(events[0].$2['title'], 'Ferry Building crawl');
        expect(events[1].$1, 'share');
        expect(
          events[1].$2['description'],
          'Snack your way down the waterfront market.',
        );
      },
    );

    testWidgets(
      'enrichment overwrites an unknown budget with the place price label',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: GeneratedExperienceCard(
                    title: 'Pricey tasting menu',
                    description: 'A splurge-worthy evening out.',
                    query: 'Plan a tasting menu evening',
                    placeQuery: 'Pricey Place San Francisco',
                    client: _ExperiencePlacesClient(),
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(r'$$$'), findsOneWidget);
      },
    );

    testWidgets(
      'a failing enrichment client still renders the card',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: GeneratedExperienceCard(
                    title: 'Resilient card',
                    description: 'Still shows up when enrichment fails.',
                    query: 'Plan something resilient',
                    placeQuery: 'Unreachable Place',
                    client: _FailingPlacesClient(),
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Resilient card'), findsOneWidget);
      },
    );
  });

  group('PlaceStoryCard', () {
    testWidgets(
      'renders the story, labeled sections, and pairings',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PlaceStoryCard(
                    title: 'Sutro Baths',
                    placeQuery: 'Sutro Baths San Francisco',
                    story: 'Ruins above the surf with a moody Pacific view.',
                    whatToNotice: 'The old cistern walls at low tide.',
                    whoWouldLikeIt: 'History buffs and tide-poolers.',
                    nearestStop: 'Muni 38 Geary',
                    weatherFit: 'Best on clear, low-wind days.',
                    nearbyPairings: const ['Cliff House', 'Lands End Trail'],
                    budgetLabel: 'Free',
                    onAction: (name, context) => events.add((name, context)),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(find.text('Sutro Baths'), findsOneWidget);
        expect(
          find.text('Ruins above the surf with a moody Pacific view.'),
          findsOneWidget,
        );
        expect(find.text('WHAT TO NOTICE'), findsOneWidget);
        expect(
          find.text('The old cistern walls at low tide.'),
          findsOneWidget,
        );
        expect(find.text("WHO IT'S FOR"), findsOneWidget);
        expect(find.text('NEAREST TRANSIT STOP'), findsOneWidget);
        expect(find.text('Muni 38 Geary'), findsOneWidget);
        expect(find.text('WEATHER FIT'), findsOneWidget);
        expect(find.text('Free'), findsOneWidget);
        expect(find.text('Cliff House'), findsOneWidget);
        expect(find.text('Lands End Trail'), findsOneWidget);

        await tester.ensureVisible(find.text('Cliff House'));
        await tester.pump();
        await tester.tap(find.text('Cliff House'));
        await tester.pump();

        expect(events, hasLength(1));
        final (name, context) = events.single;
        expect(name, 'open_place');
        expect(
          context['query'],
          'Tell me about Cliff House near Sutro Baths',
        );
        expect(context['placeQuery'], 'Cliff House');
      },
    );

    testWidgets(
      'an unknown nearestStop renders a muted Unknown value',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PlaceStoryCard(
                    title: 'Mystery ruin',
                    placeQuery: 'Mystery ruin San Francisco',
                    story: 'An overgrown foundation nobody can place.',
                    nearestStop: 'unknown',
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.text('Unknown'), findsOneWidget);
      },
    );

    testWidgets(
      "enrichment adds rating, open-now, accessibility, and today's hours",
      (tester) async {
        final today = DateTime.now().weekday;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PlaceStoryCard(
                    title: 'Story Place',
                    placeQuery: 'Story Place San Francisco',
                    story: 'A grounded story with real facts.',
                    client: _StoryPlacesClient(),
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('4.6 (1200)'), findsOneWidget);
        expect(find.text('Open now'), findsOneWidget);
        expect(find.text('Step-free entrance'), findsOneWidget);
        expect(find.text('HOURS'), findsOneWidget);
        expect(
          find.text(_storyWeekdayDescriptions[today - 1]),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Save dispatches a delegate-compatible itinerary context',
      (tester) async {
        final events = <(String, Map<String, Object?>)>[];
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PlaceStoryCard(
                    title: 'Story Place',
                    placeQuery: 'Story Place San Francisco',
                    story: 'A grounded story with real facts.',
                    client: _StoryPlacesClient(),
                    onAction: (name, context) => events.add((name, context)),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save'));
        await tester.pump();

        expect(events, hasLength(1));
        final (name, context) = events.single;
        expect(name, 'add_itinerary_stop');

        final stop = ItineraryStop.fromAction(context, localId: 'test-stop');
        expect(stop.title, 'Story Place');
        expect(stop.address, '99 Story Ave, San Francisco, CA');
        expect(stop.category, 'Museum');
        expect(stop.latitude, 37.77);
        expect(stop.longitude, -122.41);
        expect(stop.placeId, 'story-place');
      },
    );

    testWidgets('Share dispatches the story context', (tester) async {
      final events = <(String, Map<String, Object?>)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 400,
                child: PlaceStoryCard(
                  title: 'Sutro Baths',
                  placeQuery: 'Sutro Baths San Francisco',
                  story: 'Ruins above the surf.',
                  onAction: (name, context) => events.add((name, context)),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('Share'));
      await tester.pump();

      expect(events, hasLength(1));
      final (name, context) = events.single;
      expect(name, 'share');
      expect(context['title'], 'Sutro Baths');
      expect(context['story'], 'Ruins above the surf.');
      expect(context['placeQuery'], 'Sutro Baths San Francisco');
    });

    testWidgets(
      'a failing enrichment client still renders the card',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 400,
                  child: PlaceStoryCard(
                    title: 'Resilient story',
                    placeQuery: 'Unreachable Place',
                    story: 'Still tells its story offline.',
                    client: _FailingPlacesClient(),
                    onAction: (_, _) {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Resilient story'), findsOneWidget);
      },
    );
  });
}

const _tokyo = SelectedCity(
  name: 'Tokyo',
  countryCode: 'JP',
  latitude: 35.6762,
  longitude: 139.6503,
  timezone: 'Asia/Tokyo',
);

const _storyWeekdayDescriptions = [
  'Monday: 9:00 AM – 5:00 PM',
  'Tuesday: 9:00 AM – 5:00 PM',
  'Wednesday: 9:00 AM – 5:00 PM',
  'Thursday: 9:00 AM – 5:00 PM',
  'Friday: 9:00 AM – 5:00 PM',
  'Saturday: 10:00 AM – 4:00 PM',
  'Sunday: 10:00 AM – 4:00 PM',
];

class _ContextHarness {
  _ContextHarness({required SelectedCity city})
    : city = SelectedCityController(city),
      forecast = _FakeForecastClient() {
    forecast.now = () => now;
    controller = ExploreContextController(
      cityController: this.city,
      preferencesController: preferences,
      forecastClient: forecast,
      now: () => now,
    );
  }

  final DateTime now = DateTime.utc(2026, 7, 3, 22, 30);
  final SelectedCityController city;
  final preferences = ExplorePreferencesController();
  final _FakeForecastClient forecast;
  late final ExploreContextController controller;

  void dispose() {
    controller.dispose();
    city.dispose();
    preferences.dispose();
  }
}

class _FakeForecastClient extends OpenMeteoForecastClient {
  DateTime Function() now = DateTime.now;

  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    return WeatherSnapshot(
      fetchedAt: now(),
      temperatureC: 18.2,
      weatherCode: 61,
      timezone: 'Asia/Tokyo',
      utcOffsetSeconds: 9 * 3600,
    );
  }
}

class _PhotoPlacesClient extends GooglePlacesClient {
  _PhotoPlacesClient() : super(apiKey: 'test-key');

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    return const [
      PlaceResult(
        id: 'photo-place',
        displayName: 'Photo Place',
        formattedAddress: '3 Market Street, San Francisco, CA',
        types: ['tourist_attraction'],
        photos: [PlacePhoto(name: 'places/photo-place/photos/photo-1')],
      ),
    ];
  }
}

class _ExperiencePlacesClient extends GooglePlacesClient {
  _ExperiencePlacesClient() : super(apiKey: 'test-key');

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    return const [
      PlaceResult(
        id: 'pricey-place',
        displayName: 'Pricey Place',
        priceLevel: 'PRICE_LEVEL_EXPENSIVE',
        types: ['restaurant'],
      ),
    ];
  }
}

class _StoryPlacesClient extends GooglePlacesClient {
  _StoryPlacesClient() : super(apiKey: 'test-key');

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    return const [
      PlaceResult(
        id: 'story-place',
        displayName: 'Story Place',
        formattedAddress: '99 Story Ave, San Francisco, CA',
        rating: 4.6,
        userRatingCount: 1200,
        openNow: true,
        latitude: 37.77,
        longitude: -122.41,
        types: ['museum'],
        photos: [PlacePhoto(name: 'places/story-place/photos/photo-1')],
        weekdayDescriptions: _storyWeekdayDescriptions,
        wheelchairAccessibleEntrance: true,
      ),
    ];
  }
}

class _FailingPlacesClient extends GooglePlacesClient {
  _FailingPlacesClient() : super(apiKey: 'test-key');

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    throw const PlacesException('scripted failure');
  }
}
