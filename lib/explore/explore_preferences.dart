import 'package:bayhop/util/json.dart' as json_util;
import 'package:flutter/foundation.dart';

enum ExploreBudget {
  any('any'),
  low(r'$'),
  medium(r'$$'),
  high(r'$$$');

  const ExploreBudget(this.label);
  final String label;
}

enum ExploreWalking { low, medium, high }

enum ExploreUserMode { local, visiting, planning, browsing }

const _unset = Object();

class ExplorePreferences {
  const ExplorePreferences({
    this.interests = const [],
    this.budget = ExploreBudget.any,
    this.walking,
    this.accessibilityNeeds = const [],
    this.durationTarget,
    this.mood,
    this.userModeOverride,
  });

  factory ExplorePreferences.fromJson(Map<String, Object?> json) =>
      ExplorePreferences(
        interests: json_util.trimmedStringList(json['interests']),
        budget:
            _enumByName(json['budget'], ExploreBudget.values) ??
            ExploreBudget.any,
        walking: _enumByName(json['walking'], ExploreWalking.values),
        accessibilityNeeds: json_util.trimmedStringList(
          json['accessibilityNeeds'],
        ),
        durationTarget: json_util.nullableTrimmedString(json['durationTarget']),
        mood: json_util.nullableTrimmedString(json['mood']),
        userModeOverride: _enumByName(
          json['userModeOverride'],
          ExploreUserMode.values,
        ),
      );

  final List<String> interests;
  final ExploreBudget budget;
  final ExploreWalking? walking;
  final List<String> accessibilityNeeds;
  final String? durationTarget;
  final String? mood;
  final ExploreUserMode? userModeOverride;

  bool get isEmpty =>
      interests.isEmpty &&
      budget == ExploreBudget.any &&
      walking == null &&
      accessibilityNeeds.isEmpty &&
      durationTarget == null &&
      mood == null &&
      userModeOverride == null;

  ExplorePreferences copyWith({
    List<String>? interests,
    ExploreBudget? budget,
    Object? walking = _unset,
    List<String>? accessibilityNeeds,
    Object? durationTarget = _unset,
    Object? mood = _unset,
    Object? userModeOverride = _unset,
  }) => ExplorePreferences(
    interests: interests ?? this.interests,
    budget: budget ?? this.budget,
    walking: identical(walking, _unset)
        ? this.walking
        : walking as ExploreWalking?,
    accessibilityNeeds: accessibilityNeeds ?? this.accessibilityNeeds,
    durationTarget: identical(durationTarget, _unset)
        ? this.durationTarget
        : durationTarget as String?,
    mood: identical(mood, _unset) ? this.mood : mood as String?,
    userModeOverride: identical(userModeOverride, _unset)
        ? this.userModeOverride
        : userModeOverride as ExploreUserMode?,
  );

  String? promptFacts() {
    final parts = <String>[
      if (interests.isNotEmpty) 'interests=${interests.join(',')}',
      if (budget != ExploreBudget.any) 'budget=${budget.label}',
      if (walking != null) 'walking=${walking!.name}',
      if (accessibilityNeeds.isNotEmpty)
        'access=${accessibilityNeeds.join(',')}',
      if (durationTarget != null) 'duration=$durationTarget',
      if (mood != null) 'mood=$mood',
    ];
    return parts.isEmpty ? null : 'Prefs: ${parts.join('; ')}.';
  }

  Map<String, Object?> toJson() => {
    'interests': interests,
    'budget': budget.name,
    'walking': ?walking?.name,
    'accessibilityNeeds': accessibilityNeeds,
    'durationTarget': ?durationTarget,
    'mood': ?mood,
    'userModeOverride': ?userModeOverride?.name,
  };
}

class ExplorePreferencesController extends ValueNotifier<ExplorePreferences> {
  ExplorePreferencesController([super.value = const ExplorePreferences()]);
}

T? _enumByName<T extends Enum>(Object? value, List<T> values) {
  final name = json_util.nullableTrimmedString(value);
  if (name == null) return null;
  for (final candidate in values) {
    if (candidate.name == name) return candidate;
  }
  return null;
}
