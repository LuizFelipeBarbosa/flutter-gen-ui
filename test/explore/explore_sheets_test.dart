import 'dart:async';

import 'package:bayhop/explore/city_search_sheet.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/preferences_sheet.dart';
import 'package:bayhop/location/location.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('CitySearchSheet search, empty, error recovery', (t) async {
    final city = SelectedCityController();
    addTearDown(city.dispose);
    var err = 0;
    final geo = FakeGeocodingClient(
      onSearch: (q) async {
        if (err == 1) throw const GeocodingException('boom');
        if (err == 2) throw StateError('network');
        return q == 'Oak' ? _oakCities : const [];
      },
    );
    Future<void> q(String s) async {
      await t.enterText(find.byType(TextField), s);
      await t.pump(const Duration(milliseconds: 400));
    }

    await _openCity(t, city, geo);
    await q('Nowhere');
    _one('No cities found for "Nowhere"');
    for (final (mode, s) in const [(1, 'Bad1'), (2, 'Bad2')]) {
      err = mode;
      await q(s);
      expect(t.takeException(), isNull);
      _one('City search is unavailable right now.');
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }
    err = 0;
    await q('Oak');
    expect(geo.queries, ['Nowhere', 'Bad1', 'Bad2', 'Oak']);
    _one('Oakland');
    _one('Oakland Park');
    await _tap(t, 'Oakland');
    final c = city.value!;
    expect((c.name, c.latitude, c.longitude), ('Oakland', 37.8044, -122.2712));
    expect(c.timezone, 'America/Los_Angeles');
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('CitySearchSheet location resolve, fallback, throw', (t) async {
    final city = SelectedCityController();
    final loc = _loc();
    addTearDown(() {
      city.dispose();
      loc.dispose();
    });

    const b = ReverseGeocodedPlace(city: 'Berkeley', countryCode: 'US');
    await _openCity(t, city, null, FakeReverseGeocodingClient(place: b), loc);
    await _tap(t, 'Use my location');
    expect(
      (city.value?.name, city.value?.isApproximate, city.value?.countryCode),
      ('Berkeley', false, 'US'),
    );
    expect(find.byType(TextField), findsNothing);

    await _openCity(t, city, null, FakeReverseGeocodingClient(), loc);
    await _tap(t, 'Use my location');
    expect((city.value?.name, city.value?.isApproximate), ('Your area', true));

    final gate = Completer<ReverseGeocodedPlace?>();
    final rev = FakeReverseGeocodingClient(onLookup: (_, _) => gate.future);
    await _openCity(t, city, null, rev, loc);
    await t.tap(find.text('Use my location'));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    gate.completeError(StateError('reverse failed'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect((city.value?.name, city.value?.isApproximate), ('Your area', true));
  });

  testWidgets('ExplorePreferencesSheet toggles and resets', (t) async {
    final ctrl = ExplorePreferencesController();
    addTearDown(ctrl.dispose);
    await _open(t, (c) => showExplorePreferencesSheet(c, controller: ctrl));
    await _tap(t, 'food');
    expect(ctrl.value.interests, ['food']);
    await _tap(t, 'food');
    expect(ctrl.value.interests, isEmpty);

    final seg = find.byType(SegmentedButton<ExploreBudget>);
    t.widget<SegmentedButton<ExploreBudget>>(seg).onSelectionChanged!({
      ExploreBudget.medium,
    });
    await t.pumpAndSettle();
    expect(ctrl.value.budget, ExploreBudget.medium);

    await _tap(t, 'cozy', 200);
    expect(ctrl.value.mood, 'cozy');
    await _tap(t, 'cozy');
    expect(ctrl.value.mood, isNull);
    await _tap(t, 'Visiting', 200);
    expect(ctrl.value.userModeOverride, ExploreUserMode.visiting);
    await _tap(t, 'Visiting');
    expect(ctrl.value.userModeOverride, isNull);
    await _tap(t, 'Reset all', -200);
    expect(ctrl.value.isEmpty, isTrue);
  });
}

void _one(String s) => expect(find.text(s), findsOneWidget);

Future<void> _tap(WidgetTester t, String s, [double dy = 0]) async {
  if (dy != 0) await t.scrollUntilVisible(find.text(s), dy);
  await t.tap(find.text(s));
  await t.pumpAndSettle();
}

const _oakCities = [
  GeocodedCity(
    name: 'Oakland',
    latitude: 37.8044,
    longitude: -122.2712,
    admin1: 'CA',
    country: 'US',
    timezone: 'America/Los_Angeles',
  ),
  GeocodedCity(name: 'Oakland Park', latitude: 26.17, longitude: -80.13),
];

Future<void> _open(
  WidgetTester t,
  Future<void> Function(BuildContext) f,
) async {
  await pumpApp(t, const SizedBox());
  unawaited(f(t.element(find.byType(SizedBox))));
  await t.pumpAndSettle();
}

Future<void> _openCity(
  WidgetTester t,
  SelectedCityController city, [
  OpenMeteoGeocodingClient? geo,
  ReverseGeocodingClient? rev,
  ValueNotifier<LocationSnapshot>? loc,
]) => _open(
  t,
  (c) => showCitySearchSheet(
    c,
    cityController: city,
    geocodingClient: geo ?? FakeGeocodingClient(),
    reverseGeocodingClient: rev,
    location: loc,
  ),
);
ValueNotifier<LocationSnapshot> _loc() {
  final n = testNow();
  const pt = LocationCoordinate(latitude: 37.8715, longitude: -122.273);
  final fix = UserLocationFix(coordinate: pt, accuracyMeters: 10, timestamp: n);
  return ValueNotifier(
    LocationSnapshot.available(capturedAt: n, fix: fix, nearestStop: null),
  );
}
