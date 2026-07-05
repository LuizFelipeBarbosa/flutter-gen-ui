import 'dart:convert';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context_store.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ExploreContextStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('saves and loads a versioned context payload', () async {
      final store = ExploreContextStore();
      const context = StoredExploreContext(
        city: SelectedCity(
          name: 'Oakland',
          countryCode: 'US',
          latitude: 37.8044,
          longitude: -122.2712,
        ),
        preferences: ExplorePreferences(
          interests: ['food'],
          budget: ExploreBudget.low,
        ),
      );

      await store.save(context);
      final loaded = await store.load();

      expect(loaded, isNotNull);
      expect(loaded!.city?.name, 'Oakland');
      expect(loaded.city?.countryCode, 'US');
      expect(loaded.preferences.interests, ['food']);
      expect(loaded.preferences.budget, ExploreBudget.low);
    });

    test('returns null when no context has been saved', () async {
      final loaded = await ExploreContextStore().load();

      expect(loaded, isNull);
    });

    test('returns null for corrupt stored data', () async {
      SharedPreferences.setMockInitialValues({
        ExploreContextStore.defaultKey: 'not json',
      });

      final loaded = await ExploreContextStore().load();

      expect(loaded, isNull);
    });

    test('returns null for an unsupported payload version', () async {
      SharedPreferences.setMockInitialValues({
        ExploreContextStore.defaultKey: jsonEncode({
          'version': 99,
          'city': {'name': 'Oakland', 'latitude': 37.8, 'longitude': -122.27},
          'preferences': <String, Object?>{},
        }),
      });

      final loaded = await ExploreContextStore().load();

      expect(loaded, isNull);
    });

    test('clear removes the stored context', () async {
      final store = ExploreContextStore();
      await store.save(
        const StoredExploreContext(
          city: SelectedCity(
            name: 'Oakland',
            latitude: 37.8,
            longitude: -122.27,
          ),
        ),
      );

      await store.clear();
      final loaded = await store.load();

      expect(loaded, isNull);
    });
  });
}
