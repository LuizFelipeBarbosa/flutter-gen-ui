import 'package:bayhop/explore/explore_game_widgets.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('InteractiveGameCard', () {
    testWidgets('renders type label, rules, reward, and checkpoints', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          InteractiveGameCard(
            gameType: 'transit_bingo',
            title: 'Transit Bingo Downtown',
            description: 'Spot five transit landmarks before you arrive.',
            rules: const ['One square per stop', 'No repeats'],
            estDurationLabel: '20 min',
            reward: 'Explorer badge',
            checkpoints: _checkpoints,
            onAction: (_, _) {},
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Transit Bingo'), findsOneWidget);
      expect(find.text('Transit Bingo Downtown'), findsOneWidget);
      expect(
        find.text('Spot five transit landmarks before you arrive.'),
        findsOneWidget,
      );
      expect(find.text('• One square per stop'), findsOneWidget);
      expect(find.text('• No repeats'), findsOneWidget);
      expect(find.text('Reward: Explorer badge'), findsOneWidget);
      expect(find.text('20 min'), findsOneWidget);
      expect(find.text('Ride BART'), findsOneWidget);
      expect(find.text('Find a mural'), findsOneWidget);
      expect(find.text('Start game'), findsOneWidget);
    });

    testWidgets('tapping a checkpoint dispatches game_check with its index', (
      tester,
    ) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          InteractiveGameCard(
            gameType: 'transit_bingo',
            title: 'Transit Bingo Downtown',
            checkpoints: _checkpoints,
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Find a mural'));

      expect(actionName, 'game_check');
      expect(actionContext?['index'], 1);
      expect(actionContext?['label'], 'Find a mural');
      expect(actionContext?['title'], 'Transit Bingo Downtown');
      expect(actionContext?['gameType'], 'transit_bingo');
    });

    testWidgets('start game dispatches game_start with checkpoints', (
      tester,
    ) async {
      String? actionName;
      Map<String, Object?>? actionContext;

      await tester.pumpWidget(
        _wrap(
          InteractiveGameCard(
            gameType: 'transit_bingo',
            title: 'Transit Bingo Downtown',
            reward: 'Explorer badge',
            estDurationLabel: '20 min',
            checkpoints: _checkpoints,
            onAction: (name, context) {
              actionName = name;
              actionContext = context;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Start game'));

      expect(actionName, 'game_start');
      expect(actionContext?['gameType'], 'transit_bingo');
      expect(actionContext?['title'], 'Transit Bingo Downtown');
      expect(actionContext?['reward'], 'Explorer badge');
      final checkpoints = actionContext!['checkpoints']! as List<Object?>;
      expect(checkpoints, hasLength(2));
      expect(
        (checkpoints.first! as Map<String, Object?>)['label'],
        'Ride BART',
      );
    });

    testWidgets('shows done rows and progress when a matching game is active', (
      tester,
    ) async {
      final controller = GameProgressController(
        initial: const GameProgressState(
          active: ActiveGameProgress(
            gameType: 'transit_bingo',
            title: 'Transit Bingo Downtown',
            checkpoints: [
              GameCheckpoint(label: 'Ride BART', done: true),
              GameCheckpoint(label: 'Find a mural'),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameProgressScope(
              controller: controller,
              child: InteractiveGameCard(
                gameType: 'transit_bingo',
                title: 'Transit Bingo Downtown',
                checkpoints: _checkpoints,
                onAction: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.byIcon(Icons.circle_outlined), findsOneWidget);
      expect(find.text('1/2 checkpoints'), findsOneWidget);
      expect(find.text('Start game'), findsNothing);
      expect(find.text('Badge earned!'), findsNothing);
    });

    testWidgets('shows a badge chip when the active game is complete', (
      tester,
    ) async {
      final controller = GameProgressController(
        initial: const GameProgressState(
          active: ActiveGameProgress(
            gameType: 'transit_bingo',
            title: 'Transit Bingo Downtown',
            checkpoints: [
              GameCheckpoint(label: 'Ride BART', done: true),
              GameCheckpoint(label: 'Find a mural', done: true),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GameProgressScope(
              controller: controller,
              child: InteractiveGameCard(
                gameType: 'transit_bingo',
                title: 'Transit Bingo Downtown',
                checkpoints: _checkpoints,
                onAction: (_, _) {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('2/2 checkpoints'), findsOneWidget);
      expect(find.text('Badge earned!'), findsOneWidget);
    });
  });
}

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

const _checkpoints = [
  GameCheckpointDraft(label: 'Ride BART', hint: 'Any station works'),
  GameCheckpointDraft(label: 'Find a mural'),
];
