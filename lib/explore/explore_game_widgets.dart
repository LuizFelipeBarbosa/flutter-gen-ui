import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/transit/_json.dart' as json_value;
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// A single checkpoint definition on an [InteractiveGameCard].
class GameCheckpointDraft {
  /// Creates a checkpoint draft.
  const GameCheckpointDraft({
    required this.label,
    this.hint,
    this.placeQuery,
  });

  /// Parses a [GameCheckpointDraft] from generated JSON.
  factory GameCheckpointDraft.fromJson(JsonMap json) {
    return GameCheckpointDraft(
      label: json_value.string(json['label'], 'Checkpoint'),
      hint: json_value.nullableString(json['hint']),
      placeQuery: json_value.nullableString(json['placeQuery']),
    );
  }

  /// The checkpoint's short description.
  final String label;

  /// An optional hint for completing this checkpoint.
  final String? hint;

  /// An optional Google Places text query hinting at this checkpoint's
  /// location.
  final String? placeQuery;
}

/// A generated interactive Explore-mode mini-game card.
///
/// This widget is stateless; live checkpoint and progress state comes from
/// [GameProgressScope]. When no scope is present (e.g. in widget tests) it
/// renders as a fresh, not-yet-started game.
class InteractiveGameCard extends StatelessWidget {
  /// Creates an interactive game card.
  const InteractiveGameCard({
    required this.gameType,
    required this.title,
    required this.checkpoints,
    required this.onAction,
    this.description,
    this.rules = const [],
    this.reward,
    this.estDurationLabel,
    super.key,
  });

  /// Parses an [InteractiveGameCard] from a generated component.
  factory InteractiveGameCard.fromContext(CatalogItemContext context) {
    final json = json_value.map(context.data);
    return InteractiveGameCard(
      gameType: json_value.string(json['gameType'], 'transit_bingo'),
      title: json_value.string(json['title'], 'Game'),
      description: json_value.nullableString(json['description']),
      rules: _stringList(json['rules']).take(5).toList(growable: false),
      checkpoints: [
        for (final item in json_value.mapList(json['checkpoints']))
          GameCheckpointDraft.fromJson(item),
      ].take(8).toList(growable: false),
      reward: json_value.nullableString(json['reward']),
      estDurationLabel: json_value.nullableString(json['estDurationLabel']),
      onAction: (name, actionContext) {
        context.dispatchEvent(
          UserActionEvent(
            name: name,
            sourceComponentId: context.id,
            context: actionContext,
          ),
        );
      },
    );
  }

  /// The raw game type identifier, e.g. `transit_bingo`.
  final String gameType;

  /// The game's display title.
  final String title;

  /// Optional short description of the game.
  final String? description;

  /// Up to five short rule bullets.
  final List<String> rules;

  /// The game's checkpoints, 2 to 8 entries.
  final List<GameCheckpointDraft> checkpoints;

  /// Optional reward description shown once the game is complete.
  final String? reward;

  /// Optional estimated duration label, e.g. "15 min".
  final String? estDurationLabel;

  /// Called with the action name and payload when the user acts on this
  /// card.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  Widget build(BuildContext context) {
    final progress = GameProgressScope.maybeOf(context);
    final active = progress?.value.active;
    final (typeLabel, typeIcon) = _gameTypeDisplayFor(gameType);

    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _GameHeaderStrip(
            icon: typeIcon,
            label: typeLabel,
            estDurationLabel: estDurationLabel,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: BayHopText.display(size: 18)),
                if (description != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    description!,
                    style: BayHopText.body(
                      color: BayHopColors.ink2,
                      height: 1.32,
                    ),
                  ),
                ],
                if (rules.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final rule in rules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $rule',
                        style: BayHopText.body(
                          size: 12.5,
                          color: BayHopColors.ink2,
                          height: 1.3,
                        ),
                      ),
                    ),
                ],
                if (reward != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.emoji_events_rounded,
                        size: 16,
                        color: BayHopColors.aiPurple,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Reward: $reward',
                          style: BayHopText.body(
                            size: 12.5,
                            weight: FontWeight.w600,
                            color: BayHopColors.ink2,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                for (var index = 0; index < checkpoints.length; index++)
                  _CheckpointRow(
                    checkpoint: checkpoints[index],
                    done: _isCheckpointDone(active, index),
                    onTap: () => onAction('game_check', {
                      'index': index,
                      'label': checkpoints[index].label,
                      'title': title,
                      'gameType': gameType,
                    }),
                  ),
                const SizedBox(height: 10),
                _actionRow(active),
              ],
            ),
          ),
        ],
      ),
    );
  }

  bool _isCheckpointDone(ActiveGameProgress? active, int index) {
    if (active == null || active.title != title) return false;
    if (index < 0 || index >= active.checkpoints.length) return false;
    return active.checkpoints[index].done;
  }

  Widget _actionRow(ActiveGameProgress? active) {
    final isActive = active != null && active.title == title;
    if (!isActive) {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: () => onAction(
            'game_start',
            {
              'gameType': gameType,
              'title': title,
              'reward': reward,
              'estDurationLabel': estDurationLabel,
              'checkpoints': [
                for (final checkpoint in checkpoints)
                  {
                    'label': checkpoint.label,
                    'hint': checkpoint.hint,
                  }..removeWhere((_, value) => value == null),
              ],
            }..removeWhere((_, value) => value == null),
          ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Start game'),
        ),
      );
    }

    return Row(
      children: [
        Text(
          '${active.completedCount}/${active.checkpoints.length} '
          'checkpoints',
          style: BayHopText.mono(
            size: 12.5,
            weight: FontWeight.w700,
            color: BayHopColors.ink2,
          ),
        ),
        if (active.isComplete) ...[
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: BayHopColors.good.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'Badge earned!',
              style: BayHopText.body(
                size: 11.5,
                weight: FontWeight.w700,
                color: BayHopColors.good,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _GameHeaderStrip extends StatelessWidget {
  const _GameHeaderStrip({
    required this.icon,
    required this.label,
    this.estDurationLabel,
  });

  final IconData icon;
  final String label;
  final String? estDurationLabel;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: const BoxDecoration(
        gradient: BayHopColors.aiGradient,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: BayHopText.body(
                size: 11,
                weight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: 0.6,
              ),
            ),
          ),
          if (estDurationLabel != null) _HeaderChip(label: estDurationLabel!),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: BayHopText.body(
          size: 11,
          weight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _CheckpointRow extends StatelessWidget {
  const _CheckpointRow({
    required this.checkpoint,
    required this.done,
    required this.onTap,
  });

  final GameCheckpointDraft checkpoint;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                done ? Icons.check_circle_rounded : Icons.circle_outlined,
                size: 20,
                color: done ? BayHopColors.good : BayHopColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      checkpoint.label,
                      style:
                          BayHopText.body(
                            weight: FontWeight.w600,
                            color: done ? BayHopColors.muted : BayHopColors.ink,
                          ).copyWith(
                            decoration: done
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                    if (checkpoint.hint != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        checkpoint.hint!,
                        style: BayHopText.body(
                          size: 11.5,
                          color: BayHopColors.faint,
                          height: 1.25,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

const Map<String, (String, IconData)> _gameTypeDisplay = {
  'transit_bingo': ('Transit Bingo', Icons.grid_on_rounded),
  'mystery_station': ('Mystery Station', Icons.help_center_rounded),
  'route_roulette': ('Route Roulette', Icons.casino_rounded),
  'neighborhood_quest': ('Neighborhood Quest', Icons.explore_rounded),
  'line_crawl': ('Line Crawl', Icons.linear_scale_rounded),
  'trivia': ('Transit Trivia', Icons.quiz_rounded),
  'passport_challenge': ('City Passport', Icons.card_membership_rounded),
};

(String, IconData) _gameTypeDisplayFor(String gameType) {
  return _gameTypeDisplay[gameType] ??
      (_titleCase(gameType), Icons.sports_esports_rounded);
}

String _titleCase(String value) {
  final words = value
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
  return words.isEmpty ? 'Game' : words.join(' ');
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value) ?json_value.nullableString(item),
  ];
}
