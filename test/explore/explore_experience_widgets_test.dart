import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_experience_widgets.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

typedef _Ev = (String, Map<String, Object?>);

void main() {
  testWidgets('ExploreHeroCard fields, Places photo, live scope', (t) async {
    const basic = ExploreHeroCard(
      city: 'Oakland',
      theme: 'Lakeside',
      greeting: 'Hi',
      contextLine: 'Model ctx',
      badges: ['Family', 'Free'],
    );
    await _pump(t, basic);
    expect(t.takeException(), isNull);
    _has('Oakland|Lakeside|Hi|Family|Free|Model ctx');
    expect(find.byIcon(Icons.travel_explore_rounded), findsOneWidget);

    final pc = FakePlacesClient(results: [_place]);
    final card = ExploreHeroCard(
      city: 'SF',
      theme: 'Fog',
      placeQuery: 'P',
      client: pc,
    );
    await _pump(t, card, settle: true);
    final img = t.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect(
      (img.imageProvider as NetworkImage).url,
      contains('maxWidthPx=1200'),
    );

    const cityVal = SelectedCity(
      name: 'Oakland',
      countryCode: 'US',
      latitude: 37.8,
      longitude: -122.27,
      timezone: 'America/Los_Angeles',
    );
    final city = SelectedCityController(cityVal);
    final prefs = ExplorePreferencesController();
    final ctrl = ExploreContextController(
      cityController: city,
      preferencesController: prefs,
      forecastClient: FakeForecastClient(),
      now: testNow,
    );
    addTearDown(() {
      ctrl.dispose();
      city.dispose();
      prefs.dispose();
    });
    const hero = ExploreHeroCard(
      city: 'Oakland',
      theme: 'Bay',
      contextLine: 'X',
    );
    await _pump(
      t,
      ExploreContextScope(controller: ctrl, child: hero),
      settle: true,
    );
    _has('18C rain · Sat 02:00');
    expect(find.text('X'), findsNothing);
  });

  testWidgets('GeneratedExperienceCard fields, actions, enrich', (t) async {
    final ev = <_Ev>[];
    final full = GeneratedExperienceCard(
      key: const ValueKey('full'),
      title: 'Ferry crawl',
      description: 'Desc.',
      query: 'Plan',
      theme: 'Food',
      whyRecommended: 'Casual bites.',
      durationLabel: '2h',
      transitDifficulty: 'easy',
      walkingLabel: '1.2 mi',
      budgetLabel: r'$$',
      bestTime: 'Mornings',
      onAction: (n, c) => ev.add((n, c)),
    );
    await _pump(t, full);
    expect(t.takeException(), isNull);
    _has(r'Ferry crawl|Food|Desc.|Casual bites.|2h|Easy|1.2 mi|$$|Mornings');
    _has('Estimated');
    for (final ic in const [
      Icons.schedule_rounded,
      Icons.tram_rounded,
      Icons.directions_walk_rounded,
      Icons.payments_rounded,
      Icons.access_time_rounded,
      Icons.auto_awesome_rounded,
    ]) {
      expect(find.byIcon(ic), findsOneWidget);
    }
    await t.tap(find.text('Ferry crawl'));
    await t.tap(find.byTooltip('Save to itinerary'));
    await t.tap(find.byTooltip('Share'));
    await t.pump();
    expect(ev.map((e) => e.$1), [
      'open_experience',
      'save_experience',
      'share',
    ]);
    final o = ev[0].$2;
    expect(
      (o['title'], o['query'], o['theme']),
      ('Ferry crawl', 'Plan', 'Food'),
    );
    expect(o['whyRecommended'], 'Casual bites.');
    expect(
      o.keys.any({'placeQuery', 'place', 'description'}.contains),
      isFalse,
    );
    expect(
      (ev[1].$2['title'], ev[2].$2['description']),
      ('Ferry crawl', 'Desc.'),
    );

    await _pump(t, _exp('Walk', diff: 'unknown'));
    _has('Unknown');
    final pr = FakePlacesClient(results: [_place]);
    await _pump(t, _exp('Menu', pq: 'P', c: pr), settle: true);
    _has(r'$$$');
    await _pump(t, _exp('Resilient', pq: 'Bad', c: _fail()), settle: true);
    expect(t.takeException(), isNull);
    _has('Resilient');
  });

  testWidgets('PlaceStoryCard sections, actions, enrich, fail', (t) async {
    final ev = <_Ev>[];
    final full = PlaceStoryCard(
      key: const ValueKey('full'),
      title: 'Sutro Baths',
      placeQuery: 'Sutro SF',
      story: 'Story.',
      whatToNotice: 'Cisterns.',
      whoWouldLikeIt: 'History.',
      nearestStop: 'Muni 38',
      weatherFit: 'Clear.',
      budgetLabel: 'Free',
      nearbyPairings: const ['Cliff House', 'Lands End'],
      onAction: (n, c) => ev.add((n, c)),
    );
    await _pump(t, full);
    expect(t.takeException(), isNull);
    _has('Sutro Baths|Story.|WHAT TO NOTICE|Cisterns.|NEAREST TRANSIT STOP');
    _has("WHO IT'S FOR|Muni 38|WEATHER FIT|Free|Cliff House|Lands End");

    await t.ensureVisible(find.text('Cliff House'));
    await t.tap(find.text('Cliff House'));
    await t.ensureVisible(find.text('Share'));
    await t.tap(find.text('Share'));
    await t.pump();
    expect(ev.map((e) => e.$1), ['open_place', 'share']);
    expect(ev[0].$2['query'], 'Tell me about Cliff House near Sutro Baths');
    expect(ev[0].$2['placeQuery'], 'Cliff House');
    expect(
      (ev[1].$2['title'], ev[1].$2['placeQuery']),
      ('Sutro Baths', 'Sutro SF'),
    );

    await _pump(t, _story('Ruin', stop: 'unknown'));
    _has('Unknown');
    ev.clear();
    final sc = FakePlacesClient(results: [_place]);
    await _pump(
      t,
      _story('Story Place', c: sc, on: (n, c) => ev.add((n, c))),
      settle: true,
    );
    _has('4.6 (1200)|Open now|Step-free entrance|HOURS');
    _has(_hours[DateTime.now().weekday - 1]);
    await t.tap(find.text('Save'));
    await t.pump();
    expect(ev.single.$1, 'add_itinerary_stop');
    final s = ItineraryStop.fromAction(ev.single.$2, localId: 'id');
    expect(
      (s.title, s.address, s.category),
      ('Story Place', '99 Story Ave', 'Museum'),
    );
    expect((s.latitude, s.longitude, s.placeId), (37.77, -122.41, 's'));
    await _pump(t, _story('Offline', c: _fail()), settle: true);
    expect(t.takeException(), isNull);
    _has('Offline');
  });
}

void _noop(String _, Map<String, Object?> _) {}
GeneratedExperienceCard _exp(
  String t, {
  String? diff,
  String? pq,
  GooglePlacesClient? c,
}) => GeneratedExperienceCard(
  key: ValueKey(t),
  title: t,
  description: 'D.',
  query: 'Q',
  transitDifficulty: diff,
  placeQuery: pq,
  client: c,
  onAction: _noop,
);
PlaceStoryCard _story(
  String t, {
  String? stop,
  GooglePlacesClient? c,
  void Function(String, Map<String, Object?>) on = _noop,
}) => PlaceStoryCard(
  key: ValueKey(t),
  title: t,
  placeQuery: '$t SF',
  story: 'S.',
  nearestStop: stop,
  client: c,
  onAction: on,
);
Future<void> _pump(WidgetTester t, Widget w, {bool settle = false}) async {
  await pumpApp(
    t,
    SingleChildScrollView(child: SizedBox(width: 400, child: w)),
  );
  await (settle ? t.pumpAndSettle() : t.pump());
}

void _has(String pipe) {
  for (final s in pipe.split('|')) {
    expect(find.text(s), findsOneWidget);
  }
}

FakePlacesClient _fail() => FakePlacesClient(
  onSearchText: (_) async => throw const PlacesException('boom'),
);

final List<String> _hours = List.generate(7, (i) => 'Day $i: 9–5');
final PlaceResult _place = PlaceResult(
  id: 's',
  displayName: 'Story Place',
  formattedAddress: '99 Story Ave',
  rating: 4.6,
  userRatingCount: 1200,
  openNow: true,
  latitude: 37.77,
  longitude: -122.41,
  priceLevel: 'PRICE_LEVEL_EXPENSIVE',
  types: const ['museum'],
  weekdayDescriptions: _hours,
  photos: const [PlacePhoto(name: 'places/s/photos/1')],
  wheelchairAccessibleEntrance: true,
);
