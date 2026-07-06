import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/foundation.dart';

/// A single step of an active Explore-mode game (e.g. a Transit Bingo
/// square).
class GameCheckpoint {
  /// Creates a checkpoint.
  const GameCheckpoint({
    required this.label,
    this.hint,
    this.done = false,
  });

  /// Parses a [GameCheckpoint] from JSON. Missing fields fall back to their
  /// defaults rather than throwing.
  factory GameCheckpoint.fromJson(Map<String, Object?> json) {
    return GameCheckpoint(
      label: json_util.nullableTrimmedString(json['label']) ?? '',
      hint: json_util.nullableTrimmedString(json['hint']),
      done: json['done'] == true,
    );
  }

  /// A short description of this step, e.g. `Ride BART`.
  final String label;

  /// An optional hint for how to complete this step.
  final String? hint;

  /// Whether this checkpoint has been completed.
  final bool done;

  /// Serializes this checkpoint to JSON.
  Map<String, Object?> toJson() {
    return {
      'label': label,
      'hint': hint,
      'done': done,
    }..removeWhere((_, value) => value == null);
  }
}

/// The game currently being played in Explore mode.
class ActiveGameProgress {
  /// Creates active game progress.
  const ActiveGameProgress({
    required this.gameType,
    required this.title,
    required this.checkpoints,
    this.reward,
    this.city,
  });

  /// Parses [ActiveGameProgress] from JSON.
  ///
  /// Throws a [FormatException] when `title` or `checkpoints` is missing.
  /// Use [tryParse] for a null-safe alternative.
  factory ActiveGameProgress.fromJson(Map<String, Object?> json) {
    final title = json_util.nullableTrimmedString(json['title']);
    if (title == null || json['checkpoints'] == null) {
      throw const FormatException(
        'Active game progress requires a title and checkpoints',
      );
    }

    return ActiveGameProgress(
      gameType: json_util.nullableTrimmedString(json['gameType']) ?? '',
      title: title,
      checkpoints: _checkpointsFromJson(json['checkpoints']),
      reward: json_util.nullableTrimmedString(json['reward']),
      city: json_util.nullableTrimmedString(json['city']),
    );
  }

  /// Parses [ActiveGameProgress] from a decoded JSON value, returning null
  /// when [value] is not a map or is missing required fields.
  static ActiveGameProgress? tryParse(Object? value) {
    if (value is! Map) return null;

    try {
      return ActiveGameProgress.fromJson(
        value.map((key, value) => MapEntry(key.toString(), value)),
      );
    } on FormatException {
      return null;
    }
  }

  /// The raw game type identifier, e.g. `transit_bingo`.
  final String gameType;

  /// The display title, e.g. `Transit Bingo`.
  final String title;

  /// An optional reward description shown once the game is complete.
  final String? reward;

  /// The city this game is scoped to, if any.
  final String? city;

  /// The ordered checkpoints for this game.
  final List<GameCheckpoint> checkpoints;

  /// The number of completed checkpoints.
  int get completedCount => checkpoints.where((c) => c.done).length;

  /// Whether every checkpoint is done and there is at least one checkpoint.
  bool get isComplete =>
      checkpoints.isNotEmpty && checkpoints.every((c) => c.done);

  /// Serializes this progress to JSON.
  Map<String, Object?> toJson() {
    return {
      'gameType': gameType,
      'title': title,
      'reward': reward,
      'city': city,
      'checkpoints': [
        for (final checkpoint in checkpoints) checkpoint.toJson(),
      ],
    }..removeWhere((_, value) => value == null);
  }
}

/// A badge earned by completing a game.
class EarnedBadge {
  /// Creates an earned badge.
  const EarnedBadge({
    required this.label,
    required this.gameType,
    required this.earnedAt,
    this.city,
  });

  /// Parses an [EarnedBadge] from JSON.
  ///
  /// Throws a [FormatException] when `label`, `gameType`, or `earnedAt` is
  /// missing or unparsable. Use [tryParse] for a null-safe alternative.
  factory EarnedBadge.fromJson(Map<String, Object?> json) {
    final label = json_util.nullableTrimmedString(json['label']);
    final gameType = json_util.nullableTrimmedString(json['gameType']);
    final earnedAt = _dateTime(json['earnedAt']);
    if (label == null || gameType == null || earnedAt == null) {
      throw const FormatException(
        'Earned badge requires label, gameType, and earnedAt',
      );
    }

    return EarnedBadge(
      label: label,
      gameType: gameType,
      earnedAt: earnedAt,
      city: json_util.nullableTrimmedString(json['city']),
    );
  }

  /// Parses an [EarnedBadge] from a decoded JSON value, returning null when
  /// [value] is not a map or is missing required fields.
  static EarnedBadge? tryParse(Object? value) {
    if (value is! Map) return null;

    try {
      return EarnedBadge.fromJson(
        value.map((key, value) => MapEntry(key.toString(), value)),
      );
    } on FormatException {
      return null;
    }
  }

  /// The badge's display label.
  final String label;

  /// The raw game type identifier this badge was earned for.
  final String gameType;

  /// The city the badge was earned in, if any.
  final String? city;

  /// When the badge was earned.
  final DateTime earnedAt;

  /// Serializes this badge to JSON, storing [earnedAt] as ISO8601.
  Map<String, Object?> toJson() {
    return {
      'label': label,
      'gameType': gameType,
      'city': city,
      'earnedAt': earnedAt.toIso8601String(),
    }..removeWhere((_, value) => value == null);
  }
}

/// The persisted state of Explore-mode games: any active game plus earned
/// badges.
class GameProgressState {
  /// Creates a game progress state.
  const GameProgressState({this.active, this.badges = const []});

  /// Parses [GameProgressState] from JSON. Malformed nested entries are
  /// skipped rather than throwing.
  factory GameProgressState.fromJson(Map<String, Object?> json) {
    return GameProgressState(
      active: ActiveGameProgress.tryParse(json['active']),
      badges: _badgesFromJson(json['badges']),
    );
  }

  /// The game currently in progress, if any.
  final ActiveGameProgress? active;

  /// Badges earned so far.
  final List<EarnedBadge> badges;

  /// Serializes this state to JSON.
  Map<String, Object?> toJson() {
    return {
      'active': active?.toJson(),
      'badges': [for (final badge in badges) badge.toJson()],
    }..removeWhere((_, value) => value == null);
  }
}

/// Owns the current Explore-mode game progress and badge history.
class GameProgressController extends ValueNotifier<GameProgressState> {
  /// Creates a controller, optionally seeded with [initial] state and a
  /// fake [now] clock (for tests).
  GameProgressController({GameProgressState? initial, DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(initial ?? const GameProgressState());

  final DateTime Function() _now;

  /// Starts [game], replacing any currently active game.
  void startGame(ActiveGameProgress game) {
    value = GameProgressState(active: game, badges: value.badges);
  }

  /// Flips the `done` state of the checkpoint at [index] on the active
  /// game.
  ///
  /// Ignores out-of-range indexes and calls when there is no active game. A
  /// badge is awarded exactly once per false-to-true transition of
  /// [ActiveGameProgress.isComplete] (i.e. completing the game); toggling a
  /// checkpoint back off and re-completing the game awards a second badge,
  /// since that is a new completion transition. Returns the awarded badge,
  /// or null when no badge was awarded.
  EarnedBadge? toggleCheckpoint(int index) {
    final active = value.active;
    if (active == null) return null;
    if (index < 0 || index >= active.checkpoints.length) return null;

    final wasComplete = active.isComplete;
    final nextCheckpoints = [
      for (var i = 0; i < active.checkpoints.length; i++)
        if (i == index)
          GameCheckpoint(
            label: active.checkpoints[i].label,
            hint: active.checkpoints[i].hint,
            done: !active.checkpoints[i].done,
          )
        else
          active.checkpoints[i],
    ];

    final nextActive = ActiveGameProgress(
      gameType: active.gameType,
      title: active.title,
      checkpoints: nextCheckpoints,
      reward: active.reward,
      city: active.city,
    );

    var nextBadges = value.badges;
    EarnedBadge? awarded;
    if (!wasComplete && nextActive.isComplete) {
      awarded = EarnedBadge(
        label: active.reward ?? '${active.title} badge',
        gameType: active.gameType,
        earnedAt: _now(),
        city: active.city,
      );
      nextBadges = [...value.badges, awarded];
    }

    value = GameProgressState(active: nextActive, badges: nextBadges);
    return awarded;
  }

  /// Clears the active game, keeping earned badges.
  void abandonGame() {
    value = GameProgressState(badges: value.badges);
  }

  /// Replaces the entire state, e.g. after loading from storage.
  void restore(GameProgressState state) {
    if (identical(value, state)) return;
    value = state;
  }

  /// A single-sentence summary of game progress for model prompts, or null
  /// when there are no badges and no active game.
  String? toPromptContext() {
    final active = value.active;
    final badges = value.badges;
    if (badges.isEmpty && active == null) return null;

    final activeClause = active == null
        ? null
        : 'active: ${active.title} ${active.completedCount}/'
              '${active.checkpoints.length} checkpoints';
    final clauses = <String>[
      if (badges.isNotEmpty) '${badges.length} badges earned',
      ?activeClause,
    ];
    return 'Games: ${clauses.join('; ')}.';
  }
}

DateTime? _dateTime(Object? value) {
  final text = json_util.nullableTrimmedString(value);
  if (text == null) return null;
  return DateTime.tryParse(text);
}

List<GameCheckpoint> _checkpointsFromJson(Object? value) {
  if (value is! List) return const [];

  return [
    for (final item in value)
      if (item is Map)
        GameCheckpoint.fromJson(
          item.map((key, value) => MapEntry(key.toString(), value)),
        ),
  ];
}

List<EarnedBadge> _badgesFromJson(Object? value) {
  if (value is! List) return const [];

  return [
    for (final item in value) ?EarnedBadge.tryParse(item),
  ];
}
