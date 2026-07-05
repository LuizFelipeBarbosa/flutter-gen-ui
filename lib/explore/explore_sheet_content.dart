import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// Starter ideas shown in the intro and the search bar's explore dropdown.
const List<ExploreStarterSuggestion> exploreStarterSuggestions = [
  ExploreStarterSuggestion(
    title: 'Surprise me with a transit-friendly mini adventure',
    placeQuery: 'Lake Merritt Oakland',
  ),
  ExploreStarterSuggestion(
    title: 'Build a snack quest with views near me',
    placeQuery: 'Ferry Building San Francisco',
  ),
  ExploreStarterSuggestion(
    title: 'Plan a playful Oakland food crawl',
    placeQuery: "Swan's Market Oakland",
  ),
  ExploreStarterSuggestion(
    title: 'Turn Berkeley by BART into a side-quest',
    placeQuery: 'Berkeley Art Museum and Pacific Film Archive',
  ),
];

class ExploreStarterSuggestion {
  const ExploreStarterSuggestion({
    required this.title,
    required this.placeQuery,
  });

  final String title;
  final String placeQuery;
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
    super.key,
  });

  final ExploreModeController controller;
  final ValueChanged<String> onSend;

  /// Opens the itinerary sheet from the add-confirmation snackbar.
  final VoidCallback? onViewItinerary;

  @override
  Widget build(BuildContext context) {
    final sidePadding = BayHopResponsive.sidePaddingFor(context);
    final actionDelegate = ExploreActionDelegate(
      controller.itineraryController,
      onViewItinerary: onViewItinerary,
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
                  child: _ExploreNavigationBar(
                    canGoBack: controller.canGoBack,
                    onBack: controller.goBack,
                    onPrompt: onSend,
                  ),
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
    if (state.isWaiting) return const _ExploreLoadingState();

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

    if (result != null) return result;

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

const List<_ExploreRemixItem> _exploreRemixItems = [
  _ExploreRemixItem(
    label: 'More scenic',
    instruction:
        'Make it more scenic with views, waterfronts, overlooks, parks, or '
        'memorable visual moments.',
    icon: Icons.landscape_rounded,
  ),
  _ExploreRemixItem(
    label: 'Cheaper',
    instruction:
        'Make it cheaper with free or low-cost stops and fewer paid tickets.',
    icon: Icons.savings_rounded,
  ),
  _ExploreRemixItem(
    label: 'Foodier',
    instruction:
        'Make it foodier with snacks, cafes, bakeries, markets, or casual '
        'meal stops.',
    icon: Icons.restaurant_rounded,
  ),
  _ExploreRemixItem(
    label: 'Less walking',
    instruction:
        'Reduce the walking and favor short hops, close clusters, and easy '
        'transit connections.',
    icon: Icons.directions_walk_rounded,
  ),
  _ExploreRemixItem(
    label: 'Surprise twist',
    instruction:
        'Add one playful surprise twist while keeping the plan practical.',
    icon: Icons.auto_awesome_rounded,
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
  return 'Remix $subject. ${item.instruction} Keep it Bay Area and '
      'transit-friendly, preserve what still works from the current result, '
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
    prompt: 'Show personalized Bay Area exploration ideas for me.',
  ),
  _ExploreNavItem(
    label: 'One Shot',
    prompt:
        'Build a one shot transit-friendly Bay Area adventure. Preview every '
        'stop before adding anything to my itinerary.',
  ),
  _ExploreNavItem(
    label: 'Nearby',
    prompt: 'Find nearby mini adventures and grounded places.',
  ),
  _ExploreNavItem(
    label: 'Food',
    prompt: 'Explore food stops, snack crawls, and coffee nearby.',
  ),
  _ExploreNavItem(
    label: 'Views',
    prompt: 'Find scenic Bay Area views and transit-friendly lookout stops.',
  ),
  _ExploreNavItem(
    label: 'Culture',
    prompt: 'Explore museums, murals, music, bookstores, and culture stops.',
  ),
  _ExploreNavItem(
    label: 'Outdoors',
    prompt: 'Explore parks, waterfronts, hikes, and outdoor stops.',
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
  });

  final bool canGoBack;
  final VoidCallback onBack;
  final ValueChanged<String> onPrompt;

  @override
  Widget build(BuildContext context) {
    return BayHopEdgeFadeChipStrip(
      child: SizedBox(
        height: 42,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _exploreNavItems.length + (canGoBack ? 1 : 0),
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            if (canGoBack && index == 0) {
              return IconButton.filledTonal(
                tooltip: 'Back',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              );
            }

            final item = _exploreNavItems[index - (canGoBack ? 1 : 0)];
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
        const ExploreSummaryCard(
          title: 'Bay Area Explorer',
          summary:
              'Pick a quest, ground real places with Google, save the best '
              'stops, then route the day in Transit.',
          badge: 'Explore',
        ),
        const SizedBox(height: 14),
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
  const _ExploreLoadingState();

  @override
  Widget build(BuildContext context) {
    return Container(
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
    );
  }
}

/// Handles explore-card add actions before they fall through to a new model
/// turn.
class ExploreActionDelegate implements ActionDelegate {
  const ExploreActionDelegate(this.itinerary, {this.onViewItinerary});

  final ItineraryController itinerary;

  /// Opens the itinerary sheet from the add-confirmation snackbar.
  final VoidCallback? onViewItinerary;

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
    }

    return false;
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
