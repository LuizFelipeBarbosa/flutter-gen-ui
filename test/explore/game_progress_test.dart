import 'package:bayhop/explore/game_progress.dart';
import 'package:flutter_test/flutter_test.dart';

ActiveGameProgress buildGame({List<bool> done = const [false, false, false]}) {
  return ActiveGameProgress(
    gameType: 'transit_bingo',
    title: 'Transit Bingo',
    reward: 'Transit Bingo champion',
    checkpoints: [
      for (var i = 0; i < done.length; i++)
        GameCheckpoint(label: 'Step $i', done: done[i]),
    ],
  );
}

void main() {
  group('GameCheckpoint / ActiveGameProgress / EarnedBadge json', () {
    test('round-trips a checkpoint through json', () {
      const checkpoint = GameCheckpoint(
        label: 'Ride BART',
        hint: 'Any station works',
        done: true,
      );

      final decoded = GameCheckpoint.fromJson(checkpoint.toJson());

      expect(decoded.label, checkpoint.label);
      expect(decoded.hint, checkpoint.hint);
      expect(decoded.done, checkpoint.done);
    });

    test(
      'ActiveGameProgress.tryParse is null on missing title/checkpoints',
      () {
        expect(ActiveGameProgress.tryParse('not a map'), isNull);
        expect(
          ActiveGameProgress.tryParse({'gameType': 'transit_bingo'}),
          isNull,
        );
        expect(
          ActiveGameProgress.tryParse({'title': 'Transit Bingo'}),
          isNull,
        );
        expect(
          ActiveGameProgress.tryParse({
            'title': 'Transit Bingo',
            'checkpoints': <Object?>[],
          }),
          isNotNull,
        );
      },
    );

    test('round-trips active game progress through json', () {
      final game = buildGame(done: [true, false, true]);

      final decoded = ActiveGameProgress.fromJson(game.toJson());

      expect(decoded.gameType, game.gameType);
      expect(decoded.title, game.title);
      expect(decoded.reward, game.reward);
      expect(decoded.completedCount, 2);
      expect(decoded.isComplete, isFalse);
    });

    test('EarnedBadge.tryParse is null on missing required fields', () {
      expect(EarnedBadge.tryParse('not a map'), isNull);
      expect(EarnedBadge.tryParse({'label': 'Champ'}), isNull);
    });

    test('round-trips an earned badge through json with ISO8601', () {
      final earnedAt = DateTime.utc(2026, 7, 4, 12);
      final badge = EarnedBadge(
        label: 'Transit Bingo champion',
        gameType: 'transit_bingo',
        city: 'Oakland',
        earnedAt: earnedAt,
      );

      final decoded = EarnedBadge.fromJson(badge.toJson());

      expect(decoded.label, badge.label);
      expect(decoded.gameType, badge.gameType);
      expect(decoded.city, badge.city);
      expect(decoded.earnedAt, earnedAt);
    });
  });

  group('GameProgressController', () {
    test('toggleCheckpoint flips done and notifies with a new identity', () {
      final controller = GameProgressController(
        initial: GameProgressState(active: buildGame()),
      );
      addTearDown(controller.dispose);

      final before = controller.value;
      var notified = false;
      controller
        ..addListener(() => notified = true)
        ..toggleCheckpoint(0);

      expect(notified, isTrue);
      expect(controller.value, isNot(same(before)));
      expect(controller.value.active!.checkpoints[0].done, isTrue);
    });

    test('out-of-range indexes are ignored', () {
      final controller = GameProgressController(
        initial: GameProgressState(active: buildGame()),
      );
      addTearDown(controller.dispose);

      final before = controller.value;
      final badge = controller.toggleCheckpoint(99);

      expect(badge, isNull);
      expect(controller.value, same(before));
    });

    test('toggleCheckpoint with no active game returns null', () {
      final controller = GameProgressController();
      addTearDown(controller.dispose);

      expect(controller.toggleCheckpoint(0), isNull);
    });

    test(
      'awards a badge exactly once on the false-to-true completion '
      'transition, and awards again on a new transition',
      () {
        final fixedNow = DateTime.utc(2026, 7, 4, 9, 30);
        final controller = GameProgressController(
          initial: GameProgressState(
            active: buildGame(done: [true, true, false]),
          ),
          now: () => fixedNow,
        );
        addTearDown(controller.dispose);

        // Completing the game (false -> true transition) awards a badge.
        final firstBadge = controller.toggleCheckpoint(2);
        expect(firstBadge, isNotNull);
        expect(firstBadge!.label, 'Transit Bingo champion');
        expect(firstBadge.gameType, 'transit_bingo');
        expect(firstBadge.earnedAt, fixedNow);
        expect(controller.value.badges, [firstBadge]);
        expect(controller.value.active!.isComplete, isTrue);

        // Toggling the same checkpoint back off un-completes the game (a
        // true -> false transition), so no badge is awarded.
        final noBadge = controller.toggleCheckpoint(2);
        expect(noBadge, isNull);
        expect(controller.value.active!.isComplete, isFalse);

        // Toggling it back on is a new false -> true transition, so a
        // second badge is awarded.
        final secondBadge = controller.toggleCheckpoint(2);
        expect(secondBadge, isNotNull);
        expect(controller.value.badges, [firstBadge, secondBadge]);
      },
    );

    test('abandonGame clears the active game but keeps badges', () {
      final fixedNow = DateTime.utc(2026, 7, 4, 9, 30);
      final controller = GameProgressController(
        initial: GameProgressState(
          active: buildGame(done: [true, true, false]),
        ),
        now: () => fixedNow,
      );
      addTearDown(controller.dispose);

      final badge = controller.toggleCheckpoint(2)!;
      controller.abandonGame();

      expect(controller.value.active, isNull);
      expect(controller.value.badges, [badge]);
    });

    test('startGame replaces the active game', () {
      final controller = GameProgressController();
      addTearDown(controller.dispose);

      controller.startGame(buildGame());
      expect(controller.value.active!.title, 'Transit Bingo');

      const other = ActiveGameProgress(
        gameType: 'scavenger_hunt',
        title: 'Scavenger Hunt',
        checkpoints: [GameCheckpoint(label: 'Find a mural')],
      );
      controller.startGame(other);

      expect(controller.value.active!.title, 'Scavenger Hunt');
    });

    test('restore replaces the whole state', () {
      final controller = GameProgressController();
      addTearDown(controller.dispose);

      final state = GameProgressState(active: buildGame());
      controller.restore(state);

      expect(controller.value, same(state));
    });

    test('toPromptContext is null with no badges and no active game', () {
      final controller = GameProgressController();
      addTearDown(controller.dispose);

      expect(controller.toPromptContext(), isNull);
    });

    test('toPromptContext reports badges and active game progress', () {
      final controller = GameProgressController(
        initial: GameProgressState(
          active: buildGame(done: [true, true, false]),
          badges: [
            EarnedBadge(
              label: 'Badge 1',
              gameType: 'transit_bingo',
              earnedAt: DateTime.utc(2026),
            ),
            EarnedBadge(
              label: 'Badge 2',
              gameType: 'scavenger_hunt',
              earnedAt: DateTime.utc(2026),
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      expect(
        controller.toPromptContext(),
        'Games: 2 badges earned; active: Transit Bingo 2/3 checkpoints.',
      );
    });

    test('toPromptContext with badges only', () {
      final controller = GameProgressController(
        initial: GameProgressState(
          badges: [
            EarnedBadge(
              label: 'Badge 1',
              gameType: 'transit_bingo',
              earnedAt: DateTime.utc(2026),
            ),
          ],
        ),
      );
      addTearDown(controller.dispose);

      expect(controller.toPromptContext(), 'Games: 1 badges earned.');
    });

    test('toPromptContext with active game only', () {
      final controller = GameProgressController(
        initial: GameProgressState(active: buildGame()),
      );
      addTearDown(controller.dispose);

      expect(
        controller.toPromptContext(),
        'Games: active: Transit Bingo 0/3 checkpoints.',
      );
    });
  });
}
