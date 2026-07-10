import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/generation_progress.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/shell/genui_plain_answer_card.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// The transit mode's sheet body: nearby-stop row, the generated result area
/// (idle content, skeleton, error card, or the model surface), and the
/// route-preview note.
///
/// Rendered inside the shell sheet's single scrollable, so this widget must
/// not introduce a vertical scrollable of its own.
class TransitSheetContent extends StatelessWidget {
  const TransitSheetContent({
    required this.controller,
    required this.locationController,
    required this.onSuggestion,
    required this.onRouteSavedItinerary,
    this.onOpenExplore,
    this.onViewItinerary,
    this.cityListenable,
    super.key,
  });

  final TransitModeController controller;
  final UserLocationController locationController;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onRouteSavedItinerary;
  final ValueChanged<String>? onOpenExplore;

  /// The reverse-geocoded city for the user's fix; makes the idle suggestion
  /// chips city-aware outside the Bay Area.
  final ValueListenable<SelectedCity?>? cityListenable;

  /// Opens the itinerary sheet from the add-confirmation snackbar.
  final VoidCallback? onViewItinerary;

  @override
  Widget build(BuildContext context) {
    final sidePadding = BayHopResponsive.sidePaddingFor(context);
    final actionDelegate = TransitActionDelegate(
      onOpenExplore: onOpenExplore,
      onSuggestion: onSuggestion,
      itineraryController: controller.itineraryController,
      onViewItinerary: onViewItinerary,
    );

    return JourneyWatchScope(
      controller: controller.journeyWatch,
      child: ValueListenableBuilder<GenUiSessionState>(
        valueListenable: controller.state,
        builder: (context, state, _) {
          final surfaceId = state.surfaces.isEmpty ? null : state.surfaces.last;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(sidePadding, 6, sidePadding, 4),
                child: TransitNearbyRow(
                  locationController: locationController,
                  onSuggestion: onSuggestion,
                ),
              ),
              ListenableBuilder(
                listenable: controller.journeyWatch,
                builder: (context, _) {
                  final watchState = controller.journeyWatch.state;
                  if (watchState.status != JourneyWatchStatus.delayed &&
                      watchState.status != JourneyWatchStatus.missing) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      sidePadding,
                      8,
                      sidePadding,
                      0,
                    ),
                    child: _JourneyWatchBanner(
                      controller: controller.journeyWatch,
                    ),
                  );
                },
              ),
              ValueListenableBuilder<bool>(
                valueListenable: controller.routePreviewUnavailable,
                builder: (context, unavailable, _) {
                  if (!unavailable) return const SizedBox.shrink();
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      sidePadding,
                      8,
                      sidePadding,
                      0,
                    ),
                    child: const _RoutePreviewUnavailableNote(),
                  );
                },
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  sidePadding,
                  14,
                  sidePadding,
                  BayHopResponsive.resultAreaBottomPaddingFor(context),
                ),
                child: _TransitResultArea(
                  state: state,
                  surfaceId: surfaceId,
                  controller: controller,
                  locationController: locationController,
                  actionDelegate: actionDelegate,
                  onSuggestion: onSuggestion,
                  onRouteSavedItinerary: onRouteSavedItinerary,
                  cityListenable: cityListenable,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _JourneyWatchBanner extends StatelessWidget {
  const _JourneyWatchBanner({required this.controller});

  final JourneyWatchController controller;

  @override
  Widget build(BuildContext context) {
    final state = controller.state;
    final target = state.target!;
    final message = state.status == JourneyWatchStatus.delayed
        ? 'Your ${target.originalDepart} ${target.lineLabel} from '
              '${target.stationName} now leaves in '
              '~${state.currentEstimateMinutes} min '
              '(+${state.driftMinutes!.abs()} min)'
        : 'Your ${target.originalDepart} ${target.lineLabel} from '
              '${target.stationName} no longer appears on the live board';

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.notifications_active_outlined,
                  size: 17,
                  color: BayHopColors.aiBlue,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: BayHopText.body(size: 12.5, height: 1.3),
                ),
              ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 2,
              children: [
                TextButton(
                  onPressed: controller.dismiss,
                  child: const Text('Dismiss'),
                ),
                TextButton(
                  onPressed: controller.replan,
                  child: const Text('Replan'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Handles transit-card actions (open Explore, submit follow-up, add stop)
/// before they fall through to a raw model interaction turn.
class TransitActionDelegate implements ActionDelegate {
  const TransitActionDelegate({
    required this.onOpenExplore,
    required this.onSuggestion,
    required this.itineraryController,
    this.onViewItinerary,
  });

  final ValueChanged<String>? onOpenExplore;
  final ValueChanged<String> onSuggestion;
  final ItineraryController? itineraryController;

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
      case 'open_explore':
        final query = _actionString(event.context['query']);
        if (query == null) return false;
        onOpenExplore?.call(query);
        return true;

      case 'follow_up':
        final query = _actionString(event.context['query']);
        if (query == null) return false;
        onSuggestion(query);
        return true;

      case 'explore_place':
        final title =
            _actionString(event.context['displayName']) ??
            _actionString(event.context['title']);
        if (title == null) return false;
        onOpenExplore?.call('Explore around $title');
        return true;

      case 'add_itinerary_stop':
        final itinerary = itineraryController;
        if (itinerary == null) return false;

        final added = itinerary.addFromAction(
          _itineraryContext(event.context),
        );
        final messenger = ScaffoldMessenger.maybeOf(context);
        final onView = onViewItinerary;
        messenger?.showSnackBar(
          SnackBar(
            content: Text(
              added ? 'Added to itinerary' : 'Already in itinerary',
            ),
            action: added && onView != null
                ? SnackBarAction(label: 'View', onPressed: onView)
                : null,
          ),
        );
        return true;
    }

    return false;
  }

  String? _actionString(Object? value) {
    final text = value?.toString().trim();
    if (text == null || text.isEmpty) return null;
    return text;
  }

  Map<String, Object?> _itineraryContext(JsonMap context) {
    final place = context['place'];
    if (place is Map) {
      return place.map((key, value) => MapEntry(key.toString(), value));
    }
    return context;
  }
}

class _RoutePreviewUnavailableNote extends StatelessWidget {
  const _RoutePreviewUnavailableNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.map_outlined,
            size: 16,
            color: BayHopColors.muted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Route preview unavailable for this trip',
              style: BayHopText.body(size: 12.5, color: BayHopColors.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _TransitResultArea extends StatelessWidget {
  const _TransitResultArea({
    required this.state,
    required this.surfaceId,
    required this.controller,
    required this.locationController,
    required this.actionDelegate,
    required this.onSuggestion,
    required this.onRouteSavedItinerary,
    this.cityListenable,
  });

  final GenUiSessionState state;
  final String? surfaceId;
  final TransitModeController controller;
  final UserLocationController locationController;
  final ActionDelegate actionDelegate;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onRouteSavedItinerary;
  final ValueListenable<SelectedCity?>? cityListenable;

  @override
  Widget build(BuildContext context) {
    if (state.isWaiting) {
      return TransitGeneratingResult(
        liveResponse: controller.session.liveResponse,
      );
    }

    final id = surfaceId;
    final surface = id == null
        ? null
        : TransitRouteSelectionScope(
            onRouteSelected: controller.handleRouteSelected,
            child: Surface(
              surfaceContext: controller.session.contextFor(id),
              actionDelegate: actionDelegate,
            ),
          );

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
          if (surface != null) ...[
            const SizedBox(height: 14),
            surface,
          ],
        ],
      );
    }

    if (surface != null) {
      if (!state.isDegraded) return surface;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GenUiDegradedBanner(
            onRegenerate: controller.session.retryLast,
          ),
          const SizedBox(height: 14),
          surface,
        ],
      );
    }

    if (state.latestText.trim().isNotEmpty) {
      return GenUiPlainAnswerCard(
        text: state.latestText,
        onShowAsCards: controller.session.retryLast,
      );
    }

    return TransitIdleContentBuilder(
      locationController: locationController,
      itineraryController: controller.itineraryController,
      cityListenable: cityListenable,
      builder: (context, content) {
        return TransitIdleResult(
          content: content,
          onAction: (action) {
            if (action.actionKey == 'route_saved_itinerary') {
              onRouteSavedItinerary();
              return;
            }
            onSuggestion(action.query);
          },
        );
      },
    );
  }
}

/// The live "nearest stop" row.
class TransitNearbyRow extends StatelessWidget {
  const TransitNearbyRow({
    required this.locationController,
    required this.onSuggestion,
    super.key,
  });

  final UserLocationController locationController;
  final ValueChanged<String> onSuggestion;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LocationSnapshot>(
      valueListenable: locationController,
      builder: (context, snapshot, _) {
        final nearest = snapshot.nearestStop;
        final hasStop = snapshot.hasLocation && nearest != null;
        final title = hasStop ? nearest.stop.name : _titleFor(snapshot);
        final subtitle = hasStop
            ? '${nearest.stop.modeLabel} · ${nearest.distanceLabel} away'
            : _subtitleFor(snapshot);

        return _NearbyRowSurface(
          title: title,
          subtitle: subtitle,
          isLocating: snapshot.status == LocationSnapshotStatus.locating,
          hasLocation: snapshot.hasLocation,
          onTap: () => _handleTap(snapshot),
        );
      },
    );
  }

  void _handleTap(LocationSnapshot snapshot) {
    final stop = snapshot.nearestStop?.stop;
    if (snapshot.hasLocation && stop != null) {
      onSuggestion('Next departures from ${stop.name}');
      return;
    }

    if (snapshot.hasLocation) {
      onSuggestion(
        'Next departures from the closest transit stop to my current '
        'location',
      );
      return;
    }

    unawaited(locationController.refresh());
  }

  String _titleFor(LocationSnapshot snapshot) {
    switch (snapshot.status) {
      case LocationSnapshotStatus.locating:
        return 'Finding nearby stops';
      case LocationSnapshotStatus.serviceDisabled:
        return 'Location services off';
      case LocationSnapshotStatus.permissionDenied:
      case LocationSnapshotStatus.permissionDeniedForever:
        return 'Location permission needed';
      case LocationSnapshotStatus.unavailable:
        return 'Location unavailable';
      case LocationSnapshotStatus.idle:
      case LocationSnapshotStatus.available:
        return 'Use current location';
    }
  }

  String _subtitleFor(LocationSnapshot snapshot) {
    switch (snapshot.status) {
      case LocationSnapshotStatus.locating:
        return 'Checking nearby transit stops';
      case LocationSnapshotStatus.serviceDisabled:
        return 'Turn on services or search by station';
      case LocationSnapshotStatus.permissionDenied:
      case LocationSnapshotStatus.permissionDeniedForever:
        return 'Search by station or update permissions';
      case LocationSnapshotStatus.unavailable:
        return snapshot.message ?? 'Search by station instead';
      case LocationSnapshotStatus.idle:
        return 'Find the closest transit stop';
      case LocationSnapshotStatus.available:
        // Located, but outside the Bay Area stop list: tapping asks for
        // departures near the user via the global source.
        return snapshot.hasLocation
            ? 'Departures near your location'
            : 'Find the closest transit stop';
    }
  }
}

class _NearbyRowSurface extends StatelessWidget {
  const _NearbyRowSurface({
    required this.title,
    required this.subtitle,
    required this.isLocating,
    required this.hasLocation,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool isLocating;
  final bool hasLocation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          decoration: BoxDecoration(
            color: const Color(0xFF76808A).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              if (hasLocation)
                const BayHopLiveDot(size: 9)
              else
                const Icon(
                  Icons.my_location_rounded,
                  size: 17,
                  color: BayHopColors.aiBlue,
                ),
              const SizedBox(width: 11),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: title,
                        style: BayHopText.body(
                          size: 13,
                          weight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: ' · $subtitle',
                        style: BayHopText.body(
                          size: 13,
                          color: BayHopColors.ink2,
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isLocating)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: BayHopColors.faint,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Builds contextual idle content (headline plus tappable starter actions)
/// from the live location and itinerary state.
class TransitIdleContentBuilder extends StatelessWidget {
  const TransitIdleContentBuilder({
    required this.locationController,
    required this.itineraryController,
    required this.builder,
    this.cityListenable,
    super.key,
  });

  static const _generator = _TransitIdleContentGenerator();

  final UserLocationController locationController;
  final ItineraryController? itineraryController;
  final ValueListenable<SelectedCity?>? cityListenable;
  final Widget Function(BuildContext, TransitIdleContent) builder;

  @override
  Widget build(BuildContext context) {
    final city = cityListenable;
    if (city == null) return _buildWithCity(context, null);

    return ValueListenableBuilder<SelectedCity?>(
      valueListenable: city,
      builder: (context, selected, _) => _buildWithCity(context, selected),
    );
  }

  Widget _buildWithCity(BuildContext context, SelectedCity? city) {
    return ValueListenableBuilder<LocationSnapshot>(
      valueListenable: locationController,
      builder: (context, snapshot, _) {
        final itinerary = itineraryController;
        if (itinerary == null) {
          return builder(
            context,
            _generator.generate(
              location: snapshot,
              itineraryStops: const [],
              city: city,
            ),
          );
        }

        return ValueListenableBuilder<List<ItineraryStop>>(
          valueListenable: itinerary,
          builder: (context, stops, _) {
            return builder(
              context,
              _generator.generate(
                location: snapshot,
                itineraryStops: stops,
                city: city,
              ),
            );
          },
        );
      },
    );
  }
}

class _TransitIdleContentGenerator {
  const _TransitIdleContentGenerator();

  static const _starterRoute = TransitIdleAction(
    actionKey: 'starter_route',
    title: 'Downtown Berkeley → SFO',
    subtitle: 'Trip · fastest 58 min',
    query: 'Downtown Berkeley to SFO, leave now',
    icon: Icons.alt_route_rounded,
    tint: Color(0x1FED1C24),
    iconColor: BayHopColors.red,
  );

  static const _starterDepartures = TransitIdleAction(
    actionKey: 'starter_departures',
    title: 'Next trains from Embarcadero',
    subtitle: 'Live departures',
    query: 'Next trains from Embarcadero',
    icon: Icons.departure_board_rounded,
    tint: Color(0x1F0091D2),
    iconColor: BayHopColors.aiBlue,
  );

  static const _starterStatus = TransitIdleAction(
    actionKey: 'starter_status',
    title: 'Is the Yellow Line delayed?',
    subtitle: 'Service status',
    query: 'Is the Yellow Line delayed?',
    icon: Icons.warning_amber_rounded,
    tint: Color(0x24E8920B),
    iconColor: BayHopColors.warn,
  );

  TransitIdleContent generate({
    required LocationSnapshot location,
    required List<ItineraryStop> itineraryStops,
    SelectedCity? city,
  }) {
    final nearest = _nearestStopFor(location);
    final hasItinerary = itineraryStops.isNotEmpty;
    // Located, but no Bay Area stop nearby: the user is in another city, so
    // the hand-tuned Bay Area starters would be dead weight.
    final isGlobal = location.hasLocation && nearest == null;

    if (nearest != null && hasItinerary) {
      return TransitIdleContent(
        actions: [
          _routeSavedItinerary(itineraryStops),
          _nearbyDepartures(nearest),
          _starterStatus,
        ],
      );
    }

    if (nearest != null) {
      return TransitIdleContent(
        actions: [
          _nearbyDepartures(nearest),
          _starterRoute,
          _starterStatus,
        ],
      );
    }

    if (isGlobal && hasItinerary) {
      final cityLabel = _cityLabel(city, location);
      return TransitIdleContent(
        actions: [
          _routeSavedItinerary(itineraryStops),
          _globalDepartures(cityLabel),
          _globalStatus(cityLabel),
        ],
      );
    }

    if (isGlobal) {
      final cityLabel = _cityLabel(city, location);
      return TransitIdleContent(
        actions: [
          _globalDepartures(cityLabel),
          _globalReach(cityLabel),
          _globalStatus(cityLabel),
        ],
      );
    }

    if (hasItinerary) {
      return TransitIdleContent(
        actions: [
          _routeSavedItinerary(itineraryStops),
          _starterDepartures,
          _starterStatus,
        ],
      );
    }

    return const TransitIdleContent(
      actions: [
        _starterRoute,
        _starterDepartures,
        _starterStatus,
      ],
    );
  }

  NearestTransitStop? _nearestStopFor(LocationSnapshot snapshot) {
    if (!snapshot.hasLocation) return null;
    return snapshot.nearestStop;
  }

  TransitIdleAction _routeSavedItinerary(List<ItineraryStop> stops) {
    final stopLabel = stops.length == 1
        ? '1 saved stop'
        : '${stops.length} saved stops';

    return TransitIdleAction(
      actionKey: 'route_saved_itinerary',
      title: 'Route saved itinerary',
      subtitle: 'Trip · $stopLabel',
      query: transitRouteRequestFor(stops)!,
      icon: Icons.bookmark_added_rounded,
      tint: const Color(0x22A855F7),
      iconColor: BayHopColors.aiPurple,
    );
  }

  TransitIdleAction _nearbyDepartures(NearestTransitStop nearest) {
    final stop = nearest.stop;

    return TransitIdleAction(
      actionKey: 'nearby_departures',
      title: 'Next departures from ${stop.name}',
      subtitle: '${stop.modeLabel} · ${nearest.distanceLabel} away',
      query: 'Next departures from ${stop.name}',
      icon: Icons.departure_board_rounded,
      tint: const Color(0x1F0091D2),
      iconColor: BayHopColors.aiBlue,
    );
  }

  TransitIdleAction _globalDepartures(String? cityLabel) {
    return TransitIdleAction(
      actionKey: 'global_departures',
      title: 'Departures near me',
      subtitle: cityLabel == null
          ? 'Live departures'
          : 'Live departures · $cityLabel',
      query:
          'Next departures from the closest transit stop to my current '
          'location',
      icon: Icons.departure_board_rounded,
      tint: const Color(0x1F0091D2),
      iconColor: BayHopColors.aiBlue,
    );
  }

  TransitIdleAction _globalReach(String? cityLabel) {
    return TransitIdleAction(
      actionKey: 'global_reach',
      title: 'Where can I go in 30 minutes?',
      subtitle: cityLabel == null ? 'Trip ideas' : 'Trip ideas · $cityLabel',
      query:
          'Show the best places I can reach by transit in about 30 '
          'minutes from my current location, with route options',
      icon: Icons.alt_route_rounded,
      tint: const Color(0x1FED1C24),
      iconColor: BayHopColors.red,
    );
  }

  TransitIdleAction _globalStatus(String? cityLabel) {
    return TransitIdleAction(
      actionKey: 'global_status',
      title: 'Any disruptions nearby?',
      subtitle: cityLabel == null
          ? 'Service status'
          : 'Service status · $cityLabel',
      query:
          'Are there any transit delays or disruptions near my current '
          'location right now?',
      icon: Icons.warning_amber_rounded,
      tint: const Color(0x24E8920B),
      iconColor: BayHopColors.warn,
    );
  }

  /// A displayable city name for the "near me" chips. Skipped for missing or
  /// placeholder labels, and for a selected city far from the user's fix —
  /// the Explore city persists across sessions, so it can be stale after
  /// travel.
  String? _cityLabel(SelectedCity? city, LocationSnapshot location) {
    if (city == null || city.isApproximate) return null;
    final name = city.name.trim();
    if (name.isEmpty) return null;

    final fix = location.fix;
    if (fix == null) return null;
    final distanceMeters = fix.coordinate.distanceTo(
      LocationCoordinate(latitude: city.latitude, longitude: city.longitude),
    );
    return distanceMeters > 60000 ? null : name;
  }
}

class TransitIdleContent {
  const TransitIdleContent({required this.actions});

  final List<TransitIdleAction> actions;
}

class TransitIdleAction {
  const TransitIdleAction({
    required this.actionKey,
    required this.title,
    required this.subtitle,
    required this.query,
    required this.icon,
    required this.tint,
    required this.iconColor,
  });

  final String actionKey;
  final String title;
  final String subtitle;
  final String query;
  final IconData icon;
  final Color tint;
  final Color iconColor;
}

/// Shown before any request: contextual prompts plus tappable actions.
class TransitIdleResult extends StatelessWidget {
  const TransitIdleResult({
    required this.content,
    required this.onAction,
    super.key,
  });

  final TransitIdleContent content;
  final ValueChanged<TransitIdleAction> onAction;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'TRY ASKING',
          style: BayHopText.body(
            size: 10.5,
            weight: FontWeight.w700,
            color: BayHopColors.faint,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        for (final action in content.actions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TransitIdleActionTile(
              key: ValueKey('idle-action-${action.actionKey}'),
              action: action,
              onTap: () => onAction(action),
            ),
          ),
      ],
    );
  }
}

/// The brief "composing" beat shown while the model streams its surface:
/// a plain skeleton card, matching the header-less explore loading state.
class TransitGeneratingResult extends StatelessWidget {
  const TransitGeneratingResult({required this.liveResponse, super.key});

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
            _SkeletonRow(widthFactor: 0.34, height: 13),
            SizedBox(height: 14),
            _SkeletonRow(widthFactor: 0.6, height: 42, radius: 11),
            SizedBox(height: 20),
            _SkeletonRow(widthFactor: 1, height: 9, radius: 5),
            SizedBox(height: 9),
            _SkeletonRow(widthFactor: 0.78, height: 9, radius: 5),
          ],
        ),
      ),
    );
  }
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({
    required this.widthFactor,
    required this.height,
    this.radius = 7,
  });

  final double widthFactor;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widthFactor,
        child: BayHopSkeletonBar(
          width: double.infinity,
          height: height,
          radius: radius,
        ),
      ),
    );
  }
}

/// One tappable starter/suggestion row, shared by the idle result area and
/// the search bar's suggestion dropdown.
class TransitIdleActionTile extends StatelessWidget {
  const TransitIdleActionTile({
    required this.action,
    required this.onTap,
    super.key,
  });

  final TransitIdleAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Row(
            children: [
              Container(
                width: BayHopResponsive.actionIconBoxFor(context),
                height: BayHopResponsive.actionIconBoxFor(context),
                decoration: BoxDecoration(
                  color: action.tint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  action.icon,
                  size: 18,
                  color: action.iconColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      action.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BayHopText.body(
                        size: 14.5,
                        weight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      action.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BayHopText.body(
                        size: 12,
                        color: BayHopColors.muted,
                      ),
                    ),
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
