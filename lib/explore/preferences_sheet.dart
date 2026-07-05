import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

/// Opens the Explore preferences editor as a modal sheet over the shell.
///
/// Every control mutates [controller] immediately; persistence is handled
/// elsewhere by a listener on that controller.
Future<void> showExplorePreferencesSheet(
  BuildContext context, {
  required ExplorePreferencesController controller,
  GameProgressController? gameProgress,
}) {
  final width = MediaQuery.sizeOf(context).width;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: width > 600 ? const BoxConstraints(maxWidth: 560) : null,
    builder: (sheetContext) {
      return PointerInterceptor(
        intercepting: kIsWeb,
        child: ExplorePreferencesSheet(
          controller: controller,
          gameProgress: gameProgress,
        ),
      );
    },
  );
}

/// The Explore preferences editor: interests, budget, walking tolerance,
/// accessibility needs, trip length, mood, and an "I am…" override.
class ExplorePreferencesSheet extends StatelessWidget {
  /// Creates an [ExplorePreferencesSheet].
  const ExplorePreferencesSheet({
    required this.controller,
    this.gameProgress,
    super.key,
  });

  /// The preferences being edited.
  final ExplorePreferencesController controller;

  /// When provided, earned game badges show at the bottom of the sheet.
  final GameProgressController? gameProgress;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return DecoratedBox(
          decoration: const BoxDecoration(
            color: BayHopColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            boxShadow: [
              BoxShadow(
                color: Color(0x2414181C),
                blurRadius: 24,
                offset: Offset(0, -8),
              ),
            ],
          ),
          child: ScaffoldMessenger(
            child: Scaffold(
              key: const ValueKey('explore-preferences-sheet'),
              backgroundColor: Colors.transparent,
              body: ValueListenableBuilder<ExplorePreferences>(
                valueListenable: controller,
                builder: (context, preferences, _) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _SheetHeader(),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          children: [
                            _InterestsSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _BudgetSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _WalkingSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _AccessibilitySection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _TripLengthSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _MoodSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            _UserModeSection(
                              preferences: preferences,
                              controller: controller,
                            ),
                            if (gameProgress != null)
                              _BadgesSection(gameProgress: gameProgress!),
                          ],
                        ),
                      ),
                      _Footer(controller: controller),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF14181C).withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          Text('Tune Explore', style: BayHopText.display(size: 18)),
          const SizedBox(height: 4),
          Text(
            'Everything is optional — it shapes what gets generated.',
            style: BayHopText.body(size: 12.5, color: BayHopColors.muted),
          ),
        ],
      ),
    );
  }
}

/// A labeled section of preference controls.
class _Section extends StatelessWidget {
  const _Section({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: BayHopText.body(
              size: 10.5,
              weight: FontWeight.w700,
              color: BayHopColors.faint,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _InterestsSection extends StatelessWidget {
  const _InterestsSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  static const _options = [
    'food',
    'coffee',
    'art',
    'museums',
    'architecture',
    'outdoors',
    'views',
    'music',
    'nightlife',
    'shopping',
    'history',
    'family',
  ];

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'INTERESTS',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in _options)
            FilterChip(
              label: Text(option),
              selected: preferences.interests.contains(option),
              onSelected: (selected) {
                final interests = [...preferences.interests];
                if (selected) {
                  interests.add(option);
                } else {
                  interests.remove(option);
                }
                controller.value = preferences.copyWith(
                  interests: interests,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _BudgetSection extends StatelessWidget {
  const _BudgetSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'BUDGET',
      child: SegmentedButton<ExploreBudget>(
        segments: [
          for (final budget in ExploreBudget.values)
            ButtonSegment(value: budget, label: Text(budget.label)),
        ],
        selected: {preferences.budget},
        onSelectionChanged: (selection) {
          controller.value = preferences.copyWith(budget: selection.first);
        },
      ),
    );
  }
}

class _WalkingSection extends StatelessWidget {
  const _WalkingSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'WALKING',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final walking in ExploreWalking.values)
            ChoiceChip(
              label: Text(walking.name),
              selected: preferences.walking == walking,
              onSelected: (selected) {
                controller.value = preferences.copyWith(
                  walking: selected ? walking : null,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _AccessibilitySection extends StatelessWidget {
  const _AccessibilitySection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  static const _options = [
    'step-free',
    'elevator access',
    'low-sensory',
    'stroller-friendly',
  ];

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'ACCESSIBILITY',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in _options)
            FilterChip(
              label: Text(option),
              selected: preferences.accessibilityNeeds.contains(option),
              onSelected: (selected) {
                final needs = [...preferences.accessibilityNeeds];
                if (selected) {
                  needs.add(option);
                } else {
                  needs.remove(option);
                }
                controller.value = preferences.copyWith(
                  accessibilityNeeds: needs,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _TripLengthSection extends StatelessWidget {
  const _TripLengthSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  static const _options = ['1h', '2h', '3h', 'half day', 'full day'];

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'TRIP LENGTH',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in _options)
            ChoiceChip(
              label: Text(option),
              selected: preferences.durationTarget == option,
              onSelected: (selected) {
                controller.value = preferences.copyWith(
                  durationTarget: selected ? option : null,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _MoodSection extends StatelessWidget {
  const _MoodSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  static const _options = [
    'cozy',
    'adventurous',
    'romantic',
    'playful',
    'chill',
    'curious',
  ];

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'MOOD',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in _options)
            ChoiceChip(
              label: Text(option),
              selected: preferences.mood == option,
              onSelected: (selected) {
                controller.value = preferences.copyWith(
                  mood: selected ? option : null,
                );
              },
            ),
        ],
      ),
    );
  }
}

class _UserModeSection extends StatelessWidget {
  const _UserModeSection({
    required this.preferences,
    required this.controller,
  });

  final ExplorePreferences preferences;
  final ExplorePreferencesController controller;

  static const Map<ExploreUserMode, String> _labels = {
    ExploreUserMode.local: 'Here now',
    ExploreUserMode.visiting: 'Visiting',
    ExploreUserMode.planning: 'Planning',
    ExploreUserMode.browsing: 'Just browsing',
  };

  @override
  Widget build(BuildContext context) {
    return _Section(
      label: 'I AM…',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _labels.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: preferences.userModeOverride == entry.key,
                  onSelected: (selected) {
                    controller.value = preferences.copyWith(
                      userModeOverride: selected ? entry.key : null,
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Cleared = detected from your location.',
            style: BayHopText.body(size: 12, color: BayHopColors.muted),
          ),
        ],
      ),
    );
  }
}

class _BadgesSection extends StatelessWidget {
  const _BadgesSection({required this.gameProgress});

  final GameProgressController gameProgress;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<GameProgressState>(
      valueListenable: gameProgress,
      builder: (context, state, _) {
        if (state.badges.isEmpty) return const SizedBox.shrink();
        return _Section(
          label: 'BADGES EARNED',
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final badge in state.badges)
                Chip(
                  avatar: const Icon(
                    Icons.emoji_events_rounded,
                    size: 16,
                    color: BayHopColors.aiPurple,
                  ),
                  label: Text(badge.label),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.controller});

  final ExplorePreferencesController controller;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () {
              controller.value = const ExplorePreferences();
            },
            child: const Text('Reset all'),
          ),
        ),
      ),
    );
  }
}
