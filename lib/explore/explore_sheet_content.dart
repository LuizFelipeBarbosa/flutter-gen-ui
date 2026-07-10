import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/shell/generation_progress.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/shell/genui_plain_answer_card.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:genui/genui.dart';

/// Starter ideas shown in the fallback intro and the search bar's explore
/// dropdown. City-agnostic: the generated overview normally replaces them.
const List<ExploreStarterSuggestion> exploreStarterSuggestions = [
  ExploreStarterSuggestion(
    title: 'Surprise me with a transit-friendly mini adventure',
  ),
  ExploreStarterSuggestion(
    title: 'Build a rainy-day indoor route',
  ),
  ExploreStarterSuggestion(
    title: 'Plan a food crawl along one transit line',
  ),
  ExploreStarterSuggestion(
    title: 'Make me a transit game for today',
  ),
];

class ExploreStarterSuggestion {
  const ExploreStarterSuggestion({
    required this.title,
    this.placeQuery,
  });

  final String title;
  final String? placeQuery;
}

/// The explore mode's sheet body: category chips, then the generated content
/// (intro, skeleton, error card, or the model surface with remix chips).
///
/// Rendered inside the shell sheet's single scrollable, so this widget must
/// not introduce a vertical scrollable of its own.
class ExploreSheetContent extends StatelessWidget {
  const ExploreSheetContent({
    required this.controller,
    required this.onSend,
    this.onViewItinerary,
    this.onStartNavigation,
    this.gameProgress,
    this.cityListenable,
    this.onEditCity,
    this.onEditPreferences,
    super.key,
  });

  final ExploreModeController controller;
  final ValueChanged<String> onSend;

  /// Opens the itinerary sheet from the add-confirmation snackbar.
  final VoidCallback? onViewItinerary;

  /// Routes the given stops in Transit mode without saving them.
  final void Function(List<ItineraryStop> stops)? onStartNavigation;

  /// Receives game start/check-off events from generated game cards.
  final GameProgressController? gameProgress;

  /// The selected explore city, shown on the leading city pill.
  final ValueListenable<SelectedCity?>? cityListenable;

  /// Opens the city picker sheet.
  final VoidCallback? onEditCity;

  /// Opens the preferences sheet.
  final VoidCallback? onEditPreferences;

  @override
  Widget build(BuildContext context) {
    final sidePadding = BayHopResponsive.sidePaddingFor(context);
    final actionDelegate = ExploreActionDelegate(
      controller.itineraryController,
      onViewItinerary: onViewItinerary,
      onStartNavigation: onStartNavigation,
      gameProgress: gameProgress,
    );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return ValueListenableBuilder<GenUiSessionState>(
          valueListenable: controller.state,
          builder: (context, state, _) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(sidePadding, 4, sidePadding, 8),
                  child: _buildNavigationBar(),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    sidePadding,
                    4,
                    sidePadding,
                    BayHopResponsive.resultAreaBottomPaddingFor(context),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: _exploreContentMaxWidth(
                              constraints.maxWidth,
                            ),
                          ),
                          child: _GeneratedExploreContent(
                            state: state,
                            controller: controller,
                            actionDelegate: actionDelegate,
                            onSend: onSend,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

extension on ExploreSheetContent {
  Widget _buildNavigationBar() {
    final cities = cityListenable;
    if (cities == null) {
      return _ExploreNavigationBar(
        canGoBack: controller.canGoBack,
        onBack: controller.goBack,
        onPrompt: onSend,
        onEditCity: onEditCity,
        onEditPreferences: onEditPreferences,
      );
    }

    return ValueListenableBuilder<SelectedCity?>(
      valueListenable: cities,
      builder: (context, city, _) {
        return _ExploreNavigationBar(
          canGoBack: controller.canGoBack,
          onBack: controller.goBack,
          onPrompt: onSend,
          cityLabel: city?.name,
          onEditCity: onEditCity,
          onEditPreferences: onEditPreferences,
        );
      },
    );
  }
}

double _exploreContentMaxWidth(double availableWidth) {
  if (availableWidth < 760) return 680;
  if (availableWidth < 1100) return availableWidth - 32;
  return 1120;
}

class _GeneratedExploreContent extends StatelessWidget {
  const _GeneratedExploreContent({
    required this.state,
    required this.controller,
    required this.actionDelegate,
    required this.onSend,
  });

  final GenUiSessionState state;
  final ExploreModeController controller;
  final ActionDelegate actionDelegate;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    if (state.isWaiting) {
      return _ExploreLoadingState(
        liveResponse: controller.session.liveResponse,
      );
    }

    final result = _buildResult();

    final error = state.error;
    if (error != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GenUiErrorCard(
            error: error,
            latestText: state.latestText,
            onRetry: controller.session.retryLast,
          ),
          if (result != null) ...[
            const SizedBox(height: 12),
            result,
          ],
        ],
      );
    }

    if (result != null) {
      if (!state.isDegraded) return result;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GenUiDegradedBanner(
            onRegenerate: controller.session.retryLast,
          ),
          const SizedBox(height: 12),
          result,
        ],
      );
    }

    if (state.latestText.trim().isNotEmpty) {
      return GenUiPlainAnswerCard(
        text: state.latestText,
        onShowAsCards: controller.session.retryLast,
      );
    }

    return _ExploreIntro(onSend: onSend);
  }

  Widget? _buildResult() {
    final snapshot = controller.selectedSnapshot;
    if (snapshot != null) {
      return _ExploreResultWithRemixes(
        request: snapshot.request,
        onSend: onSend,
        child: Surface(
          surfaceContext: snapshot.surfaceContext,
          actionDelegate: actionDelegate,
        ),
      );
    }

    final surfaces = state.surfaces;
    if (surfaces.isEmpty) return null;

    return _ExploreResultWithRemixes(
      request: controller.latestRequest,
      onSend: onSend,
      child: Surface(
        surfaceContext: controller.session.contextFor(surfaces.last),
        actionDelegate: actionDelegate,
      ),
    );
  }
}

class _ExploreResultWithRemixes extends StatelessWidget {
  const _ExploreResultWithRemixes({
    required this.child,
    required this.request,
    required this.onSend,
  });

  final Widget child;
  final String request;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        child,
        const SizedBox(height: 10),
        _ExploreRemixStrip(request: request, onSend: onSend),
      ],
    );
  }
}

/// Static fallback for the generated RegenerationActions card, mirroring
/// the spec's refinement set so every result stays refinable even when the
/// model omits the card.
const List<_ExploreRemixItem> _exploreRemixItems = [
  _ExploreRemixItem(
    label: 'More like this',
    instruction: 'Generate more experiences with the same vibe but new places.',
    icon: Icons.auto_awesome_rounded,
  ),
  _ExploreRemixItem(
    label: 'Cheaper',
    instruction:
        'Make it cheaper with free or low-cost stops and fewer paid tickets.',
    icon: Icons.savings_rounded,
  ),
  _ExploreRemixItem(
    label: 'Less walking',
    instruction:
        'Reduce the walking and favor short hops, close clusters, and easy '
        'transit connections.',
    icon: Icons.directions_walk_rounded,
  ),
  _ExploreRemixItem(
    label: 'No transfers',
    instruction:
        'Rework it to avoid transfers; prefer single-line or single-vehicle '
        'routes.',
    icon: Icons.swap_horiz_rounded,
  ),
  _ExploreRemixItem(
    label: 'Add food',
    instruction: 'Add a fitting food or snack stop without derailing the plan.',
    icon: Icons.restaurant_rounded,
  ),
  _ExploreRemixItem(
    label: 'Indoor',
    instruction: 'Make it indoor-friendly so bad weather does not spoil it.',
    icon: Icons.umbrella_rounded,
  ),
  _ExploreRemixItem(
    label: 'More scenic',
    instruction:
        'Make it more scenic with views, waterfronts, overlooks, parks, or '
        'memorable visual moments.',
    icon: Icons.landscape_rounded,
  ),
  _ExploreRemixItem(
    label: 'Adventurous',
    instruction: 'Make it more adventurous with a bolder, less obvious plan.',
    icon: Icons.explore_rounded,
  ),
  _ExploreRemixItem(
    label: 'Safer at night',
    instruction:
        'Optimize for late-night safety: well-lit busy stops, reliable late '
        'service, and an easy return route.',
    icon: Icons.nightlight_round,
  ),
];

class _ExploreRemixItem {
  const _ExploreRemixItem({
    required this.label,
    required this.instruction,
    required this.icon,
  });

  final String label;
  final String instruction;
  final IconData icon;
}

class _ExploreRemixStrip extends StatelessWidget {
  const _ExploreRemixStrip({
    required this.request,
    required this.onSend,
  });

  final String request;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _exploreRemixItems.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = _exploreRemixItems[index];
            return ActionChip(
              label: Text(item.label),
              avatar: Icon(item.icon, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: () => onSend(_remixPrompt(item, request)),
            );
          },
        ),
      ),
    );
  }
}

String _remixPrompt(_ExploreRemixItem item, String request) {
  final subject = _remixSubject(request);
  return 'Remix $subject. ${item.instruction} Keep it transit-friendly for '
      'the selected city, preserve what still works from the current result, '
      'and render a fresh Explore answer.';
}

String _remixSubject(String request) {
  final normalized = request.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (normalized.isEmpty) return 'the current Explore result';
  return 'the current Explore result/request "$normalized"';
}

const List<_ExploreNavItem> _exploreNavItems = [
  _ExploreNavItem(
    label: 'For You',
    prompt: 'Show personalized exploration ideas for my selected city.',
  ),
  _ExploreNavItem(
    label: 'One Shot',
    prompt:
        'Build a one shot transit-friendly adventure in my selected city. '
        'Preview every stop before adding anything to my itinerary.',
  ),
  _ExploreNavItem(
    label: 'Games',
    prompt:
        'Create a transit game for my city: bingo, mystery station, line '
        'crawl, or a passport challenge.',
  ),
  _ExploreNavItem(
    label: 'Nearby',
    prompt: 'Find nearby mini adventures and grounded places.',
  ),
  _ExploreNavItem(
    label: 'Food',
    prompt: 'Explore food stops, snack crawls, and coffee by transit.',
  ),
  _ExploreNavItem(
    label: 'Views',
    prompt: 'Find scenic views and transit-friendly lookout stops.',
  ),
  _ExploreNavItem(
    label: 'Culture',
    prompt: 'Explore museums, murals, music, bookstores, and culture stops.',
  ),
  _ExploreNavItem(
    label: 'Outdoors',
    prompt: 'Explore parks, waterfronts, walks, and outdoor stops.',
  ),
  _ExploreNavItem(
    label: 'Saved Stops',
    prompt: 'Suggest branches that complement my saved itinerary stops.',
  ),
];

class _ExploreNavItem {
  const _ExploreNavItem({
    required this.label,
    required this.prompt,
  });

  final String label;
  final String prompt;
}

class _ExploreNavigationBar extends StatelessWidget {
  const _ExploreNavigationBar({
    required this.canGoBack,
    required this.onBack,
    required this.onPrompt,
    this.cityLabel,
    this.onEditCity,
    this.onEditPreferences,
  });

  final bool canGoBack;
  final VoidCallback onBack;
  final ValueChanged<String> onPrompt;
  final String? cityLabel;
  final VoidCallback? onEditCity;
  final VoidCallback? onEditPreferences;

  @override
  Widget build(BuildContext context) {
    final leading = <Widget>[
      if (canGoBack)
        IconButton.filledTonal(
          tooltip: 'Back',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      if (onEditCity != null)
        ActionChip(
          key: const ValueKey('explore-city-pill'),
          avatar: const Icon(
            Icons.location_city_rounded,
            size: 16,
            color: BayHopColors.aiBlue,
          ),
          label: Text(cityLabel ?? 'Choose city'),
          labelStyle: BayHopText.body(
            size: 13,
            weight: FontWeight.w700,
            color: BayHopColors.aiBlue,
          ),
          side: const BorderSide(color: Color(0x330091D2)),
          backgroundColor: const Color(0x140091D2),
          visualDensity: VisualDensity.compact,
          onPressed: onEditCity,
        ),
      if (onEditPreferences != null)
        IconButton.filledTonal(
          key: const ValueKey('explore-tune-button'),
          tooltip: 'Tune Explore',
          onPressed: onEditPreferences,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.tune_rounded, size: 18),
        ),
    ];

    return BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 42,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _exploreNavItems.length + leading.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            if (index < leading.length) return leading[index];

            final item = _exploreNavItems[index - leading.length];
            return ActionChip(
              label: Text(item.label),
              onPressed: () => onPrompt(item.prompt),
              avatar: _navIconFor(item.label),
              visualDensity: VisualDensity.compact,
            );
          },
        ),
      ),
    );
  }

  Widget? _navIconFor(String label) {
    final icon = switch (label) {
      'For You' => Icons.auto_awesome_rounded,
      'One Shot' => Icons.bolt_rounded,
      'Games' => Icons.videogame_asset_rounded,
      'Nearby' => Icons.near_me_rounded,
      'Food' => Icons.restaurant_rounded,
      'Views' => Icons.landscape_rounded,
      'Culture' => Icons.museum_rounded,
      'Outdoors' => Icons.park_rounded,
      'Saved Stops' => Icons.bookmark_rounded,
      _ => null,
    };
    if (icon == null) return null;
    return Icon(icon, size: 16);
  }
}

class _ExploreIntro extends StatelessWidget {
  const _ExploreIntro({required this.onSend});

  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRY EXPLORING',
          style: BayHopText.body(
            size: 10.5,
            weight: FontWeight.w700,
            color: BayHopColors.faint,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        for (final suggestion in exploreStarterSuggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ExplorerOptionCard(
              title: suggestion.title,
              query: suggestion.title,
              placeQuery: suggestion.placeQuery,
              badge: 'Start',
              onAction: (_, context) => onSend(context['query'].toString()),
            ),
          ),
      ],
    );
  }
}

class _ExploreLoadingState extends StatelessWidget {
  const _ExploreLoadingState({required this.liveResponse});

  final ValueListenable<String> liveResponse;

  @override
  Widget build(BuildContext context) {
    return GenerationProgress(
      liveResponse: liveResponse,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: bayHopCardDecoration(),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BayHopSkeletonBar(width: 180, height: 16),
            SizedBox(height: 16),
            BayHopSkeletonBar(width: double.infinity, height: 68, radius: 15),
            SizedBox(height: 10),
            BayHopSkeletonBar(width: double.infinity, height: 68, radius: 15),
          ],
        ),
      ),
    );
  }
}

/// Handles explore-card actions client-side before they fall through to a
/// new model turn.
///
/// Save/edit/share/navigation/game actions never reach the model; branch taps
/// (open_experience, open_place) and regenerate instructions intentionally
/// fall through so the session runs a new generation turn.
class ExploreActionDelegate implements ActionDelegate {
  const ExploreActionDelegate(
    this.itinerary, {
    this.onViewItinerary,
    this.onStartNavigation,
    this.gameProgress,
  });

  final ItineraryController itinerary;

  /// Opens the itinerary sheet from the add-confirmation snackbar.
  final VoidCallback? onViewItinerary;

  /// Routes the given stops in Transit mode without saving them.
  final void Function(List<ItineraryStop> stops)? onStartNavigation;

  /// Tracks game starts, checkpoint check-offs, and earned badges.
  final GameProgressController? gameProgress;

  @override
  bool handleEvent(
    BuildContext context,
    UiEvent event,
    SurfaceContext genUiContext,
    Widget Function(SurfaceDefinition, Catalog, String, DataContext)
    buildWidget,
  ) {
    if (event is! UserActionEvent) return false;

    switch (event.name) {
      case 'add_itinerary_stop':
      case 'save_experience':
        final added = itinerary.addFromAction(_itineraryContext(event.context));
        _showSnackBar(
          context,
          added ? 'Added to itinerary' : 'Already in itinerary',
          withView: added,
        );
        return true;

      case 'add_itinerary_stops':
        final result = itinerary.addFromActions(
          _itineraryContexts(event.context['stops']),
        );
        _showSnackBar(
          context,
          _bulkAddMessage(result),
          withView: result.added > 0,
        );
        return true;

      case 'apply_itinerary_edits':
        final editResult = applyItineraryEditOperations(
          itinerary.value,
          itineraryEditOperationsFromJson(event.context['operations']),
        );
        if (editResult.appliedCount > 0) {
          itinerary.replaceAll(editResult.stops);
        }
        _showSnackBar(
          context,
          'Applied ${editResult.appliedCount} of '
          '${editResult.totalCount} changes',
        );
        return true;

      case 'share':
        unawaited(
          Clipboard.setData(ClipboardData(text: _shareText(event.context))),
        );
        _showSnackBar(context, 'Copied to clipboard');
        return true;

      case 'start_navigation':
        final stops = _navigationStops(event.context);
        if (stops.isEmpty) {
          _showSnackBar(context, 'Nothing to navigate to yet');
        } else {
          onStartNavigation?.call(stops);
        }
        return true;

      case 'game_start':
        final game = _gameFromContext(event.context);
        final progress = gameProgress;
        if (game != null && progress != null) {
          progress.startGame(game);
          _showSnackBar(context, 'Game on! Check off stops as you go.');
        }
        return true;

      case 'game_check':
        final progress = gameProgress;
        final active = progress?.value.active;
        final title = _contextString(event.context, 'title');
        if (progress == null || active == null || active.title != title) {
          _showSnackBar(context, 'Tap Start game first');
          return true;
        }
        // Prefer matching by label: a regenerated card with the same title
        // may order its checkpoints differently than the active game.
        var index = _contextInt(event.context, 'index');
        final label = _contextString(event.context, 'label');
        if (label != null) {
          final byLabel = active.checkpoints.indexWhere(
            (checkpoint) => checkpoint.label == label,
          );
          if (byLabel != -1) index = byLabel;
        }
        if (index == null) return true;
        final badge = progress.toggleCheckpoint(index);
        if (badge != null) {
          _showSnackBar(context, 'Badge earned: ${badge.label}');
        }
        return true;
    }

    return false;
  }

  /// Builds the un-saved route stops for a start_navigation action: either
  /// the timeline's ordered `stops` list, or a single destination from a
  /// route preview.
  List<ItineraryStop> _navigationStops(JsonMap context) {
    final rawStops = context['stops'];
    if (rawStops is List) {
      final contexts = _itineraryContexts(rawStops);
      return [
        for (var index = 0; index < contexts.length; index++)
          ItineraryStop.fromAction(contexts[index], localId: 'nav-$index'),
      ];
    }

    final destination = Map<String, Object?>.of(_itineraryContext(context));
    final destinationLabel = _contextString(context, 'destinationLabel');
    if (destinationLabel != null) destination['title'] = destinationLabel;
    final stop = ItineraryStop.fromAction(destination, localId: 'nav-0');
    if (stop.title == 'Stop' && stop.latitude == null) return const [];
    return [stop];
  }

  ActiveGameProgress? _gameFromContext(JsonMap context) {
    final title = _contextString(context, 'title');
    final gameType = _contextString(context, 'gameType');
    final rawCheckpoints = context['checkpoints'];
    if (title == null || gameType == null || rawCheckpoints is! List) {
      return null;
    }

    final checkpoints = <GameCheckpoint>[
      for (final item in rawCheckpoints)
        if (item is Map)
          GameCheckpoint(
            label: item['label']?.toString() ?? 'Checkpoint',
            hint: item['hint']?.toString(),
          ),
    ];
    if (checkpoints.isEmpty) return null;

    return ActiveGameProgress(
      gameType: gameType,
      title: title,
      reward: _contextString(context, 'reward'),
      checkpoints: checkpoints,
    );
  }

  String _shareText(JsonMap context) {
    final parts = <String>[
      for (final key in const [
        'title',
        'theme',
        'description',
        'story',
        'whyRecommended',
        'placeQuery',
      ])
        ?_contextString(context, key),
    ];
    if (parts.isEmpty) return 'Found with BayHop Explore';
    return '${parts.join('\n')}\n— found with BayHop Explore';
  }

  String? _contextString(JsonMap context, String key) {
    final value = context[key]?.toString().trim();
    return value == null || value.isEmpty ? null : value;
  }

  int? _contextInt(JsonMap context, String key) {
    final value = context[key];
    if (value is int) return value;
    if (value is num) return value.round();
    return int.tryParse(value?.toString() ?? '');
  }

  Map<String, Object?> _itineraryContext(JsonMap context) {
    final place = context['place'];
    if (place is Map) {
      return place.map((key, value) => MapEntry(key.toString(), value));
    }
    return context;
  }

  List<Map<String, Object?>> _itineraryContexts(Object? value) {
    if (value is! List) return const [];

    return [
      for (final item in value)
        if (item is Map)
          _itineraryContext(
            item.map((key, value) => MapEntry(key.toString(), value)),
          ),
    ];
  }

  String _bulkAddMessage(ItineraryAddResult result) {
    if (result.added == 0) return 'All stops already in itinerary';

    final addedLabel = result.added == 1
        ? 'Added 1 stop'
        : 'Added ${result.added} stops';
    if (result.skipped == 0) return addedLabel;

    final skippedLabel = result.skipped == 1
        ? 'skipped 1 duplicate'
        : 'skipped ${result.skipped} duplicates';
    return '$addedLabel, $skippedLabel';
  }

  void _showSnackBar(
    BuildContext context,
    String message, {
    bool withView = false,
  }) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final onView = onViewItinerary;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(message),
        action: withView && onView != null
            ? SnackBarAction(label: 'View', onPressed: onView)
            : null,
      ),
    );
  }
}
