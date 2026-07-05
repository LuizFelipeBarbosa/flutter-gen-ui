import 'package:bayhop/explore/explore_preferences.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExplorePreferences', () {
    test('defaults represent nothing set', () {
      const preferences = ExplorePreferences();

      expect(preferences.interests, isEmpty);
      expect(preferences.budget, ExploreBudget.any);
      expect(preferences.walking, isNull);
      expect(preferences.accessibilityNeeds, isEmpty);
      expect(preferences.durationTarget, isNull);
      expect(preferences.mood, isNull);
      expect(preferences.userModeOverride, isNull);
      expect(preferences.isEmpty, isTrue);
    });

    test('isEmpty is false once any field is set', () {
      const preferences = ExplorePreferences(interests: ['food']);

      expect(preferences.isEmpty, isFalse);
    });

    test('copyWith sets fields without touching the rest', () {
      const preferences = ExplorePreferences();

      final updated = preferences.copyWith(
        interests: ['food', 'art'],
        budget: ExploreBudget.low,
        walking: ExploreWalking.low,
        accessibilityNeeds: ['step-free'],
        durationTarget: '3h',
        mood: 'cozy',
        userModeOverride: ExploreUserMode.visiting,
      );

      expect(updated.interests, ['food', 'art']);
      expect(updated.budget, ExploreBudget.low);
      expect(updated.walking, ExploreWalking.low);
      expect(updated.accessibilityNeeds, ['step-free']);
      expect(updated.durationTarget, '3h');
      expect(updated.mood, 'cozy');
      expect(updated.userModeOverride, ExploreUserMode.visiting);
    });

    test('copyWith with no arguments leaves nullable fields unchanged', () {
      const preferences = ExplorePreferences(
        walking: ExploreWalking.medium,
        durationTarget: '2h',
        mood: 'chill',
        userModeOverride: ExploreUserMode.local,
      );

      final updated = preferences.copyWith(budget: ExploreBudget.high);

      expect(updated.walking, ExploreWalking.medium);
      expect(updated.durationTarget, '2h');
      expect(updated.mood, 'chill');
      expect(updated.userModeOverride, ExploreUserMode.local);
      expect(updated.budget, ExploreBudget.high);
    });

    test('copyWith clears nullable fields when passed null explicitly', () {
      const preferences = ExplorePreferences(
        walking: ExploreWalking.medium,
        durationTarget: '2h',
        mood: 'chill',
        userModeOverride: ExploreUserMode.local,
      );

      final cleared = preferences.copyWith(
        walking: null,
        durationTarget: null,
        mood: null,
        userModeOverride: null,
      );

      expect(cleared.walking, isNull);
      expect(cleared.durationTarget, isNull);
      expect(cleared.mood, isNull);
      expect(cleared.userModeOverride, isNull);
    });

    test('round-trips through json with enums stored by name', () {
      const preferences = ExplorePreferences(
        interests: ['food', 'art'],
        budget: ExploreBudget.medium,
        walking: ExploreWalking.high,
        accessibilityNeeds: ['step-free'],
        durationTarget: '3h',
        mood: 'cozy',
        userModeOverride: ExploreUserMode.planning,
      );

      final decoded = ExplorePreferences.fromJson(preferences.toJson());

      expect(decoded.interests, preferences.interests);
      expect(decoded.budget, preferences.budget);
      expect(decoded.walking, preferences.walking);
      expect(decoded.accessibilityNeeds, preferences.accessibilityNeeds);
      expect(decoded.durationTarget, preferences.durationTarget);
      expect(decoded.mood, preferences.mood);
      expect(decoded.userModeOverride, preferences.userModeOverride);
    });

    test('unknown enum names fall back to their default on decode', () {
      final decoded = ExplorePreferences.fromJson({
        'budget': 'bogus',
        'walking': 'bogus',
        'userModeOverride': 'bogus',
      });

      expect(decoded.budget, ExploreBudget.any);
      expect(decoded.walking, isNull);
      expect(decoded.userModeOverride, isNull);
    });

    test('promptFacts is null when empty', () {
      expect(const ExplorePreferences().promptFacts(), isNull);
    });

    test('promptFacts includes only set parts in order', () {
      const preferences = ExplorePreferences(
        interests: ['food', 'art'],
        budget: ExploreBudget.low,
        walking: ExploreWalking.low,
        accessibilityNeeds: ['step-free'],
        durationTarget: '3h',
        mood: 'cozy',
      );

      expect(
        preferences.promptFacts(),
        r'Prefs: interests=food,art; budget=$; walking=low; '
        'access=step-free; duration=3h; mood=cozy.',
      );
    });

    test('promptFacts omits budget when it is the default "any"', () {
      const preferences = ExplorePreferences(mood: 'cozy');

      expect(preferences.promptFacts(), 'Prefs: mood=cozy.');
    });
  });

  group('ExplorePreferencesController', () {
    test('defaults to const ExplorePreferences()', () {
      final controller = ExplorePreferencesController();
      addTearDown(controller.dispose);

      expect(controller.value.isEmpty, isTrue);
    });
  });
}
