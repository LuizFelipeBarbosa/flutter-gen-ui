import 'package:bayhop/explore/explore_game_widgets.dart';
import 'package:bayhop/explore/explore_itinerary_edit_widgets.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('InteractiveGameCard renders, dispatches, tracks', (t) async {
    final ev = <(String, Map<String, Object?>)>[];
    final card = InteractiveGameCard(
      gameType: 'transit_bingo',
      title: 'Transit Bingo',
      description: 'Spot five.',
      estDurationLabel: '20 min',
      rules: const ['One square', 'No repeats'],
      reward: 'Explorer',
      checkpoints: _checkpoints,
      onAction: (n, c) => ev.add((n, c)),
    );
    await _pump(t, card);
    for (final s in 'Transit Bingo|Spot five.|• One square|• No repeats'.split(
      '|',
    )) {
      expect(find.text(s), findsWidgets);
    }
    for (final s
        in 'Reward: Explorer|20 min|Ride BART|Find mural|Start game'.split(
          '|',
        )) {
      expect(find.text(s), findsOneWidget);
    }

    await t.tap(find.text('Find mural'));
    await t.tap(find.text('Start game'));
    expect(ev.map((e) => e.$1), ['game_check', 'game_start']);
    final c0 = ev[0].$2;
    expect(
      (c0['index'], c0['label'], c0['gameType']),
      (1, 'Find mural', 'transit_bingo'),
    );
    expect(ev[1].$2['reward'], 'Explorer');
    final cps = ev[1].$2['checkpoints']! as List<Object?>;
    expect(
      (cps.length, (cps.first! as Map<String, Object?>)['label']),
      (2, 'Ride BART'),
    );
    const active = ActiveGameProgress(
      gameType: 'transit_bingo',
      title: 'Transit Bingo',
      checkpoints: [
        GameCheckpoint(label: 'Ride BART', done: true),
        GameCheckpoint(label: 'Find mural'),
      ],
    );
    final ctrl = GameProgressController(
      initial: const GameProgressState(active: active),
    );
    addTearDown(ctrl.dispose);
    const scoped = InteractiveGameCard(
      gameType: 'transit_bingo',
      title: 'Transit Bingo',
      checkpoints: _checkpoints,
      onAction: _noop,
    );
    await pumpApp(t, GameProgressScope(controller: ctrl, child: scoped));
    expect(find.byIcon(PhosphorIconsFill.checkCircle), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.circle), findsOneWidget);
    _one('1/2 checkpoints');
    _none('Start game');
    _none('Badge earned!');
    ctrl.toggleCheckpoint(1);
    await t.pump();
    _one('2/2 checkpoints');
    _one('Badge earned!');
  });

  testWidgets('ItineraryEditProposal diff, dispatch, disabled', (t) async {
    final ctrl = ItineraryController()
      ..replaceAll(_stops(['Museum', 'Cafe', 'Park']));
    addTearDown(ctrl.dispose);
    String? act;
    Map<String, Object?>? ctx;

    final prop = ItineraryEditProposal(
      summary: 'Cuts backtracking.',
      operations: _ops,
      onAction: (n, c) => (act, ctx) = (n, c),
    );
    await _pump(t, ItineraryScope(controller: ctrl, child: prop));
    expect(_st(t, 'Museum')?.decoration, TextDecoration.lineThrough);
    expect(_st(t, 'Park')?.decoration, TextDecoration.lineThrough);
    final gal = _st(t, 'Gallery');
    expect(
      (gal?.color, gal?.fontWeight),
      (BayHopColors.good, FontWeight.w700),
    );
    final cafeY = t.getTopLeft(find.text('Cafe').last).dy;
    expect(cafeY, lessThan(t.getTopLeft(find.text('Gallery')).dy));

    await t.tap(find.text('Apply changes'));
    expect((act, ctx?['operations']), ('apply_itinerary_edits', _ops));
    expect(ctrl.value.map((s) => s.title), ['Museum', 'Cafe', 'Park']);

    const disabled = 'These suggestions no longer match your itinerary';
    const noScope = ItineraryEditProposal(
      summary: 'No scope.',
      operations: _ops,
      onAction: _noop,
    );
    await _pump(t, noScope);
    _one('No scope.');
    _one(disabled);
    _none('Apply changes');

    ctrl.replaceAll(_stops(['Harbor']));
    const badOp = {'op': 'move', 'targetTitle': 'Missing', 'newIndex': 0};
    const bad = ItineraryEditProposal(
      summary: 'Bad.',
      operations: [badOp],
      onAction: _noop,
    );
    await _pump(t, ItineraryScope(controller: ctrl, child: bad));
    _one(disabled);
    _none('Apply changes');
  });
}

void _noop(String _, Map<String, Object?> _) {}
void _one(String s) => expect(find.text(s), findsOneWidget);
void _none(String s) => expect(find.text(s), findsNothing);
TextStyle? _st(WidgetTester t, String s) => t.widget<Text>(find.text(s)).style;
Future<void> _pump(WidgetTester t, Widget w) =>
    pumpApp(t, SingleChildScrollView(child: w));
List<ItineraryStop> _stops(List<String> ts) => [
  for (final s in ts) ItineraryStop(localId: s, title: s),
];

const _checkpoints = [
  GameCheckpointDraft(label: 'Ride BART', hint: 'Any station'),
  GameCheckpointDraft(label: 'Find mural'),
];
const Map<String, Object?> _gal = {
  'title': 'Gallery',
  'category': 'Art',
  'durationMinutes': 45,
};
const List<Map<String, Object?>> _ops = [
  {'op': 'move', 'targetTitle': 'Cafe', 'newIndex': 0},
  {'op': 'remove', 'targetTitle': 'Museum'},
  {'op': 'replace', 'targetTitle': 'Park', 'replacement': _gal},
];
