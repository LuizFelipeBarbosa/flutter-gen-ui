import 'dart:convert';

import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('GameProgressStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('saves and loads a versioned game progress payload', () async {
      final store = GameProgressStore();
      final state = GameProgressState(
        active: const ActiveGameProgress(
          gameType: 'transit_bingo',
          title: 'Transit Bingo',
          reward: 'Transit Bingo champion',
          checkpoints: [
            GameCheckpoint(label: 'Ride BART', done: true),
            GameCheckpoint(label: 'Ride Muni'),
          ],
        ),
        badges: [
          EarnedBadge(
            label: 'Scavenger Hunt champion',
            gameType: 'scavenger_hunt',
            city: 'Oakland',
            earnedAt: DateTime.utc(2026, 7, 4),
          ),
        ],
      );

      await store.save(state);
      final loaded = await store.load();

      expect(loaded, isNotNull);
      expect(loaded!.active?.title, 'Transit Bingo');
      expect(loaded.active?.checkpoints.first.done, isTrue);
      expect(loaded.badges, hasLength(1));
      expect(loaded.badges.single.label, 'Scavenger Hunt champion');
      expect(loaded.badges.single.earnedAt, DateTime.utc(2026, 7, 4));
    });

    test('returns null when nothing has been saved', () async {
      final loaded = await GameProgressStore().load();

      expect(loaded, isNull);
    });

    test('returns null for corrupt stored data', () async {
      SharedPreferences.setMockInitialValues({
        GameProgressStore.defaultKey: 'not json',
      });

      final loaded = await GameProgressStore().load();

      expect(loaded, isNull);
    });

    test('returns null for an unsupported payload version', () async {
      SharedPreferences.setMockInitialValues({
        GameProgressStore.defaultKey: jsonEncode({
          'version': 99,
          'active': null,
          'badges': <Object?>[],
        }),
      });

      final loaded = await GameProgressStore().load();

      expect(loaded, isNull);
    });

    test('clear removes the stored progress', () async {
      final store = GameProgressStore();
      await store.save(
        GameProgressState(
          badges: [
            EarnedBadge(
              label: 'Badge',
              gameType: 'transit_bingo',
              earnedAt: DateTime.utc(2026),
            ),
          ],
        ),
      );

      await store.clear();
      final loaded = await store.load();

      expect(loaded, isNull);
    });
  });
}
