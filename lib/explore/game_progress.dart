import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/foundation.dart';

class GameCheckpoint {
  const GameCheckpoint({required this.label, this.hint, this.done = false});

  factory GameCheckpoint.fromJson(Map<String, Object?> json) => GameCheckpoint(
    label: json_util.trimmedString(json['label']),
    hint: json_util.nullableTrimmedString(json['hint']),
    done: json['done'] == true,
  );

  final String label;
  final String? hint;
  final bool done;

  Map<String, Object?> toJson() => {
    'label': label,
    'hint': ?hint,
    'done': done,
  };
}

class ActiveGameProgress {
  const ActiveGameProgress({
    required this.gameType,
    required this.title,
    required this.checkpoints,
    this.reward,
    this.city,
  });

  factory ActiveGameProgress.fromJson(Map<String, Object?> json) {
    final title = json_util.nullableTrimmedString(json['title']);
    if (title == null || json['checkpoints'] == null) {
      throw const FormatException(
        'Active game progress requires a title and checkpoints',
      );
    }
    return ActiveGameProgress(
      gameType: json_util.trimmedString(json['gameType']),
      title: title,
      checkpoints: [
        for (final item in json_util.strictMapList(json['checkpoints']))
          GameCheckpoint.fromJson(item),
      ],
      reward: json_util.nullableTrimmedString(json['reward']),
      city: json_util.nullableTrimmedString(json['city']),
    );
  }

  static ActiveGameProgress? tryParse(Object? value) {
    if (value is! Map) return null;
    try {
      return ActiveGameProgress.fromJson(json_util.map(value));
    } on FormatException {
      return null;
    }
  }

  final String gameType;
  final String title;
  final String? reward;
  final String? city;
  final List<GameCheckpoint> checkpoints;

  int get completedCount => checkpoints.where((c) => c.done).length;
  bool get isComplete =>
      checkpoints.isNotEmpty && checkpoints.every((c) => c.done);

  Map<String, Object?> toJson() => {
    'gameType': gameType,
    'title': title,
    'reward': ?reward,
    'city': ?city,
    'checkpoints': [for (final c in checkpoints) c.toJson()],
  };
}

class EarnedBadge {
  const EarnedBadge({
    required this.label,
    required this.gameType,
    required this.earnedAt,
    this.city,
  });

  factory EarnedBadge.fromJson(Map<String, Object?> json) {
    final label = json_util.nullableTrimmedString(json['label']);
    final gameType = json_util.nullableTrimmedString(json['gameType']);
    final rawDate = json_util.nullableTrimmedString(json['earnedAt']);
    final earnedAt = rawDate == null ? null : DateTime.tryParse(rawDate);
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

  static EarnedBadge? tryParse(Object? value) {
    if (value is! Map) return null;
    try {
      return EarnedBadge.fromJson(json_util.map(value));
    } on FormatException {
      return null;
    }
  }

  final String label;
  final String gameType;
  final String? city;
  final DateTime earnedAt;

  Map<String, Object?> toJson() => {
    'label': label,
    'gameType': gameType,
    'city': ?city,
    'earnedAt': earnedAt.toIso8601String(),
  };
}

class GameProgressState {
  const GameProgressState({this.active, this.badges = const []});

  factory GameProgressState.fromJson(Map<String, Object?> json) =>
      GameProgressState(
        active: ActiveGameProgress.tryParse(json['active']),
        badges: json['badges'] is List
            ? [
                for (final item in json['badges']! as List)
                  ?EarnedBadge.tryParse(item),
              ]
            : const [],
      );

  final ActiveGameProgress? active;
  final List<EarnedBadge> badges;

  Map<String, Object?> toJson() => {
    if (active != null) 'active': active!.toJson(),
    'badges': [for (final b in badges) b.toJson()],
  };
}

class GameProgressController extends ValueNotifier<GameProgressState> {
  GameProgressController({GameProgressState? initial, DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(initial ?? const GameProgressState());

  final DateTime Function() _now;

  void startGame(ActiveGameProgress game) {
    value = GameProgressState(active: game, badges: value.badges);
  }

  EarnedBadge? toggleCheckpoint(int index) {
    final active = value.active;
    if (active == null || index < 0 || index >= active.checkpoints.length) {
      return null;
    }
    final wasComplete = active.isComplete;
    final nextCheckpoints = [
      for (var i = 0; i < active.checkpoints.length; i++)
        i == index
            ? GameCheckpoint(
                label: active.checkpoints[i].label,
                hint: active.checkpoints[i].hint,
                done: !active.checkpoints[i].done,
              )
            : active.checkpoints[i],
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

  void abandonGame() => value = GameProgressState(badges: value.badges);

  void restore(GameProgressState state) {
    if (!identical(value, state)) value = state;
  }

  String? toPromptContext() {
    final active = value.active;
    final badges = value.badges;
    if (badges.isEmpty && active == null) return null;
    final activeClause = active == null
        ? null
        : 'active: ${active.title} ${active.completedCount}/'
              '${active.checkpoints.length} checkpoints';
    final clauses = [
      if (badges.isNotEmpty) '${badges.length} badges earned',
      ?activeClause,
    ];
    return 'Games: ${clauses.join('; ')}.';
  }
}
