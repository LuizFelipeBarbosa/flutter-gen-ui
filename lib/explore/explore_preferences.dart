import 'package:flutter/foundation.dart';

/// The user's rough budget preference for Explore suggestions.
enum ExploreBudget {
  /// No budget preference.
  any,

  /// Low budget, e.g. free or under $10.
  low,

  /// Medium budget.
  medium,

  /// High budget.
  high;

  /// A short display label, e.g. `$$` for [medium].
  String get label {
    switch (this) {
      case ExploreBudget.any:
        return 'any';
      case ExploreBudget.low:
        return r'$';
      case ExploreBudget.medium:
        return r'$$';
      case ExploreBudget.high:
        return r'$$$';
    }
  }
}

/// The user's willingness to walk between stops.
enum ExploreWalking {
  /// Prefers minimal walking.
  low,

  /// Comfortable with a moderate amount of walking.
  medium,

  /// Comfortable with lots of walking.
  high,
}

/// An override for how the app should treat the user for Explore
/// suggestions, regardless of what location signals imply.
enum ExploreUserMode {
  /// The user lives in or near the selected city.
  local,

  /// The user is visiting the selected city.
  visiting,

  /// The user is planning a future trip to the selected city.
  planning,

  /// The user is casually browsing without a specific trip in mind.
  browsing,
}

const _unset = Object();

/// Immutable Explore-mode preferences supplied by the user.
///
/// The default constructor represents "nothing set." Use [copyWith] to
/// change fields; nullable fields use a private sentinel default so callers
/// can explicitly clear them (pass `null`) instead of leaving them
/// unchanged (omit the argument).
class ExplorePreferences {
  /// Creates preferences. All fields default to "unset."
  const ExplorePreferences({
    this.interests = const [],
    this.budget = ExploreBudget.any,
    this.walking,
    this.accessibilityNeeds = const [],
    this.durationTarget,
    this.mood,
    this.userModeOverride,
  });

  /// Parses [ExplorePreferences] from JSON.
  ///
  /// Enum values are matched by name; unknown or missing names fall back to
  /// their default.
  factory ExplorePreferences.fromJson(Map<String, Object?> json) {
    return ExplorePreferences(
      interests: _stringList(json['interests']),
      budget: _enumByName(
        json['budget'],
        ExploreBudget.values,
        ExploreBudget.any,
      ),
      walking: _nullableEnumByName(json['walking'], ExploreWalking.values),
      accessibilityNeeds: _stringList(json['accessibilityNeeds']),
      durationTarget: _string(json['durationTarget']),
      mood: _string(json['mood']),
      userModeOverride: _nullableEnumByName(
        json['userModeOverride'],
        ExploreUserMode.values,
      ),
    );
  }

  /// Free-form interest tags, e.g. `['food', 'art']`.
  final List<String> interests;

  /// The user's budget preference.
  final ExploreBudget budget;

  /// The user's walking tolerance, or null when unset.
  final ExploreWalking? walking;

  /// Free-form accessibility needs, e.g. `['step-free']`.
  final List<String> accessibilityNeeds;

  /// A free-form target duration, e.g. `3h`.
  final String? durationTarget;

  /// A free-form mood descriptor, e.g. `cozy`.
  final String? mood;

  /// An explicit override for how the app should treat the user.
  final ExploreUserMode? userModeOverride;

  /// Whether every field is at its default ("nothing set") value.
  bool get isEmpty =>
      interests.isEmpty &&
      budget == ExploreBudget.any &&
      walking == null &&
      accessibilityNeeds.isEmpty &&
      durationTarget == null &&
      mood == null &&
      userModeOverride == null;

  /// Returns a copy with the given fields changed.
  ///
  /// For nullable fields, pass `null` explicitly to clear them; omit the
  /// argument to leave the current value unchanged.
  ExplorePreferences copyWith({
    List<String>? interests,
    ExploreBudget? budget,
    Object? walking = _unset,
    List<String>? accessibilityNeeds,
    Object? durationTarget = _unset,
    Object? mood = _unset,
    Object? userModeOverride = _unset,
  }) {
    return ExplorePreferences(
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
  }

  /// A single-sentence summary of the set preferences for model prompts, or
  /// null when [isEmpty].
  String? promptFacts() {
    if (isEmpty) return null;

    final parts = <String>[
      if (interests.isNotEmpty) 'interests=${interests.join(',')}',
      if (budget != ExploreBudget.any) 'budget=${budget.label}',
      if (walking != null) 'walking=${walking!.name}',
      if (accessibilityNeeds.isNotEmpty)
        'access=${accessibilityNeeds.join(',')}',
      if (durationTarget != null) 'duration=$durationTarget',
      if (mood != null) 'mood=$mood',
    ];
    return 'Prefs: ${parts.join('; ')}.';
  }

  /// Serializes these preferences to JSON. Enum values are stored by name.
  Map<String, Object?> toJson() {
    return {
      'interests': interests,
      'budget': budget.name,
      'walking': walking?.name,
      'accessibilityNeeds': accessibilityNeeds,
      'durationTarget': durationTarget,
      'mood': mood,
      'userModeOverride': userModeOverride?.name,
    }..removeWhere((_, value) => value == null);
  }
}

/// Holds the current Explore-mode preferences.
class ExplorePreferencesController extends ValueNotifier<ExplorePreferences> {
  /// Creates a controller, defaulting to `const ExplorePreferences()`.
  ExplorePreferencesController([super.value = const ExplorePreferences()]);
}

String? _string(Object? value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) ?_string(item)];
}

T _enumByName<T extends Enum>(Object? value, List<T> values, T fallback) {
  final name = _string(value);
  if (name == null) return fallback;
  for (final candidate in values) {
    if (candidate.name == name) return candidate;
  }
  return fallback;
}

T? _nullableEnumByName<T extends Enum>(Object? value, List<T> values) {
  final name = _string(value);
  if (name == null) return null;
  for (final candidate in values) {
    if (candidate.name == name) return candidate;
  }
  return null;
}
