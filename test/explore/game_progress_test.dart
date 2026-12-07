import 'package:bayhop/explore/game_progress.dart';
import 'package:flutter_test/flutter_test.dart';

ActiveGameProgress _game([List<bool> done = const [false, false, false]]) =>
    ActiveGameProgress(
      gameType: 'transit_bingo',
      title: 'Transit Bingo',
      reward: 'Transit Bingo champion',
      checkpoints: [
        for (var i = 0; i < done.length; i++)
          GameCheckpoint(label: 'Step $i', done: done[i]),
      ],
    );

EarnedBadge _badge(String label, String type, [DateTime? at]) => EarnedBadge(
  label: label,
  gameType: type,
  earnedAt: at ?? DateTime.utc(2026),
);

void main() {
  test('json round-trips and tryParse validation', () {
    const cp = GameCheckpoint(label: 'Ride BART', hint: 'Hint', done: true);
    expect(GameCheckpoint.fromJson(cp.toJson()).toJson(), cp.toJson());

    for (final b in [
      'bad',
      {'gameType': 'x'},
      {'title': 'T'},
    ]) {
      expect(ActiveGameProgress.tryParse(b), isNull);
    }
    expect(
      ActiveGameProgress.tryParse({'title': 'T', 'checkpoints': <Object?>[]}),
      isNotNull,
    );
    final g = _game([true, false, true]);
    final dg = ActiveGameProgress.fromJson(g.toJson());
    expect(dg.toJson(), g.toJson());
    expect((dg.completedCount, dg.isComplete), (2, false));

    expect(EarnedBadge.tryParse('bad'), isNull);
    expect(EarnedBadge.tryParse({'label': 'Champ'}), isNull);
    final t = DateTime.utc(2026, 7, 4, 12);
    final b = EarnedBadge(
      label: 'Transit Bingo champion',
      gameType: 'transit_bingo',
      city: 'Oakland',
      earnedAt: t,
    );
    final db = EarnedBadge.fromJson(b.toJson());
    expect(db.toJson(), b.toJson());
    expect(db.earnedAt, t);
  });

  test('GameProgressController toggle, bounds, badges, abandon', () {
    final empty = GameProgressController();
    addTearDown(empty.dispose);
    expect(empty.toggleCheckpoint(0), isNull);

    final now = DateTime.utc(2026, 7, 4, 9, 30);
    final c = GameProgressController(
      initial: GameProgressState(active: _game([false, true, true])),
      now: () => now,
    );
    addTearDown(c.dispose);

    final before = c.value;
    expect(c.toggleCheckpoint(99), isNull);
    expect(c.value, same(before));

    var notified = false;
    c.addListener(() => notified = true);
    final b1 = c.toggleCheckpoint(0);
    expect((notified, c.value.active!.checkpoints[0].done), (true, true));
    expect(c.value, isNot(same(before)));
    expect(c.value.active!.isComplete, isTrue);
    expect(b1?.label, 'Transit Bingo champion');
    expect((b1?.gameType, b1?.earnedAt), ('transit_bingo', now));
    expect(c.value.badges, [b1]);

    expect(c.toggleCheckpoint(0), isNull);
    expect(c.value.active!.isComplete, isFalse);
    final b2 = c.toggleCheckpoint(0);
    expect(b2, isNotNull);
    expect(c.value.badges, [b1, b2]);

    c.abandonGame();
    expect(c.value.active, isNull);
    expect(c.value.badges, [b1, b2]);
  });

  test('GameProgressController startGame, restore, prompt', () {
    final c = GameProgressController();
    addTearDown(c.dispose);
    expect(c.toPromptContext(), isNull);

    c.startGame(_game());
    expect(c.value.active!.title, 'Transit Bingo');
    expect(
      c.toPromptContext(),
      'Games: active: Transit Bingo 0/3 checkpoints.',
    );

    const other = ActiveGameProgress(
      gameType: 'scavenger_hunt',
      title: 'Scavenger Hunt',
      checkpoints: [GameCheckpoint(label: 'Find a mural')],
    );
    c.startGame(other);
    expect(c.value.active!.title, 'Scavenger Hunt');

    final b1 = _badge('Badge 1', 'transit_bingo');
    final b2 = _badge('Badge 2', 'scavenger_hunt');
    final s = GameProgressState(
      active: _game([true, true, false]),
      badges: [b1, b2],
    );
    c.restore(s);
    expect(c.value, same(s));
    expect(
      c.toPromptContext(),
      'Games: 2 badges earned; active: Transit Bingo 2/3 checkpoints.',
    );
    c.restore(GameProgressState(badges: [b1]));
    expect(c.toPromptContext(), 'Games: 1 badges earned.');
  });
}
