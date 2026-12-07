import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_image_resolver.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

final _t0 = DateTime.utc(2026, 7, 3, 22, 30);

SelectedCity _c(String n, [String? cc, String? tz, bool approx = false]) =>
    SelectedCity(
      name: n,
      countryCode: cc,
      timezone: tz,
      isApproximate: approx,
      latitude: 37.8044,
      longitude: -122.2712,
    );

void _has(String text, String parts) {
  for (final p in parts.split(' | ')) {
    expect(text, contains(p));
  }
}

void main() {
  test('SelectedCity json, tryParse, label, promptFacts', () {
    const full = SelectedCity(
      name: 'Oakland',
      admin1: 'California',
      country: 'United States',
      countryCode: 'US',
      latitude: 37.8044,
      longitude: -122.2712,
      timezone: 'America/Los_Angeles',
      isApproximate: true,
    );
    expect(SelectedCity.fromJson(full.toJson()).toJson(), full.toJson());
    expect(SelectedCity.tryParse('bad'), isNull);
    expect(SelectedCity.tryParse(<String, Object?>{}), isNull);
    expect(SelectedCity.tryParse({'name': 'O', 'latitude': 1}), isNull);
    const ok = {'name': 'O', 'latitude': 1, 'longitude': 2};
    expect(SelectedCity.tryParse(ok), isNotNull);
    const us = SelectedCity(
      name: 'Oakland',
      country: 'United States',
      latitude: 0,
      longitude: 0,
    );
    expect(full.displayLabel, 'Oakland, US');
    expect(us.displayLabel, 'Oakland, United States');
    expect(_c('Oakland').displayLabel, 'Oakland');
    final f = _c('Oakland', 'US', 'America/Los_Angeles').promptFacts();
    expect(f, 'City: Oakland, US (37.80, -122.27, tz America/Los_Angeles).');
    final noTz = _c('Oakland', 'US');
    expect(noTz.promptFacts(), 'City: Oakland, US (37.80, -122.27).');
    const af = 'City: approximate Your area (37.80, -122.27).';
    expect(_c('Your area', null, null, true).promptFacts(), af);
  });

  test('ExplorePreferences defaults, copyWith, json, prompt', () {
    const empty = ExplorePreferences();
    expect(empty.isEmpty, isTrue);
    expect(const ExplorePreferences(interests: ['food']).isEmpty, isFalse);
    expect(empty.toJson(), const {
      'interests': <String>[],
      'budget': 'any',
      'accessibilityNeeds': <String>[],
    });
    final set = empty.copyWith(
      interests: ['food', 'art'],
      budget: ExploreBudget.low,
      walking: ExploreWalking.low,
      accessibilityNeeds: ['step-free'],
      durationTarget: '3h',
      mood: 'cozy',
      userModeOverride: ExploreUserMode.visiting,
    );
    expect(ExplorePreferences.fromJson(set.toJson()).toJson(), set.toJson());
    final kept = set.copyWith(budget: ExploreBudget.high);
    expect(kept.toJson(), {...set.toJson(), 'budget': 'high'});
    final clr = kept.copyWith(
      walking: null,
      durationTarget: null,
      mood: null,
      userModeOverride: null,
    );
    expect(clr.toJson().keys, ['interests', 'budget', 'accessibilityNeeds']);
    const bogus = {'budget': 'x', 'walking': 'x', 'userModeOverride': 'x'};
    expect(ExplorePreferences.fromJson(bogus).isEmpty, isTrue);
    const m = ExplorePreferences(userModeOverride: ExploreUserMode.local);
    expect((empty.promptFacts(), m.promptFacts()), (null, null));
    const allFacts =
        r'Prefs: interests=food,art; budget=$; walking=low; '
        'access=step-free; duration=3h; mood=cozy.';
    expect(set.promptFacts(), allFacts);
    const cozy = ExplorePreferences(mood: 'cozy');
    expect(cozy.promptFacts(), 'Prefs: mood=cozy.');
  });

  test('ExploreContextController weather, mode, city change', () async {
    final oak = _c('Oakland', 'US', 'America/Los_Angeles');
    const tyo = SelectedCity(
      name: 'Tokyo',
      countryCode: 'JP',
      latitude: 35.6762,
      longitude: 139.6503,
      timezone: 'Asia/Tokyo',
    );
    final h = _H();
    expect(h.prefs.value.isEmpty, isTrue);
    _has(
      h.ctx,
      'City: not selected | Local time in city: unknown. | '
      'Weather in city: unknown. | User mode: browsing. | Grounding:',
    );
    expect(h.fx.fetchCount, 0);
    // First city selection emits no CITY CHANGED; _t0 + 9h -> Sat 07:30.
    await h.pick(tyo);
    final ctx = h.ctx;
    expect(ctx, isNot(contains('CITY CHANGED')));
    _has(
      ctx,
      'City: Tokyo, JP | Weather in city: 18C rain. | '
      'Local time in city: Sat 07:30.',
    );
    expect(h.fx.fetchCount, 1);
    await h.ctrl.ensureFreshWeather();
    expect(h.fx.fetchCount, 1);
    h.now = h.now.add(const Duration(minutes: 20));
    await h.ctrl.ensureFreshWeather();
    expect(h.fx.fetchCount, 2);
    h.fail = true;
    await h.pick(oak);
    _has(
      h.ctx,
      'CITY CHANGED to Oakland, US. | Weather in city: unknown. | '
      'Local time in city: unknown.',
    );
    h.move(37.82, -122.27);
    expect(h.ctrl.userMode, ExploreUserMode.local);
    h.move(37.33, -121.89);
    expect(h.ctrl.userMode, ExploreUserMode.visiting);
    h.move(34.05, -118.24);
    expect(h.ctrl.userMode, ExploreUserMode.browsing);
    h.prefs.value = const ExplorePreferences(
      interests: ['food', 'art'],
      budget: ExploreBudget.low,
      walking: ExploreWalking.low,
      userModeOverride: ExploreUserMode.planning,
    );
    expect(h.ctrl.userMode, ExploreUserMode.planning);
    const game = ActiveGameProgress(
      gameType: 'transit_bingo',
      title: 'Transit Bingo',
      checkpoints: [GameCheckpoint(label: 'Ride a train')],
    );
    h.games.startGame(game);
    h.fail = false;
    await h.pick(tyo);
    expect(h.fx.fetchCount, 4);
    _has(
      h.ctx,
      'CITY CHANGED to Tokyo, JP. | interests=food,art | '
      r'budget=$ | Transit Bingo',
    );
    expect(h.ctx, isNot(contains('CITY CHANGED')));
  });

  test('explore_image_resolver fallbacks and URL validation', () {
    expect(fallbackExploreImageUrlFor(['Oakland', 'coffee']), isNull);
    expect(fallbackExploreImageUrlFor(const []), isNull);
    const ok = 'https://places.googleapis.com/v1/places/a/photos/b/media?key=k';
    expect(isUsableExploreImageUrl(ok), isTrue);
    const badUrls =
        '    | http://a.test/a.jpg | https://example.com/a.jpg | '
        'https://placehold.co/600x400 | https://images.unsplash.com/photo-1';
    for (final bad in [null, ...badUrls.split(' | ')]) {
      expect(isUsableExploreImageUrl(bad), isFalse);
    }
  });
}

class _H {
  _H() : loc = ValueNotifier(LocationSnapshot.idle(capturedAt: _t0)) {
    fx = FakeForecastClient(
      onFetch: (_, _) async => fail
          ? throw const WeatherException('fail')
          : WeatherSnapshot(
              fetchedAt: now,
              temperatureC: 18.2,
              weatherCode: 61,
              timezone: 'Asia/Tokyo',
              utcOffsetSeconds: 9 * 3600,
            ),
    );
    ctrl = ExploreContextController(
      cityController: city,
      preferencesController: prefs,
      locationListenable: loc,
      forecastClient: fx,
      gameProgress: games,
      now: () => now,
    );
    addTearDown(() {
      for (final d in <ChangeNotifier>[ctrl, city, prefs, games, loc]) {
        d.dispose();
      }
    });
  }

  DateTime now = _t0;
  bool fail = false;
  final city = SelectedCityController();
  final prefs = ExplorePreferencesController();
  final games = GameProgressController();
  final ValueNotifier<LocationSnapshot> loc;
  late final FakeForecastClient fx;
  late final ExploreContextController ctrl;
  String get ctx => ctrl.toPromptContext();
  Future<void> pick(SelectedCity c) {
    city.value = c;
    return pumpEventQueue();
  }

  void move(double lat, double lng) => loc.value = LocationSnapshot.available(
    capturedAt: _t0,
    fix: UserLocationFix(
      coordinate: LocationCoordinate(latitude: lat, longitude: lng),
      accuracyMeters: 12,
      timestamp: _t0,
    ),
    nearestStop: null,
  );
}
