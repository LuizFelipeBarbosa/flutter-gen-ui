import 'dart:async';

import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/_json.dart' as json_value;
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// How strongly a generated card's facts are grounded in a live source.
enum BayHopConfidence {
  /// Backed by a live, just-fetched source (e.g. a resolved route).
  live,

  /// A verified, curated fact.
  verified,

  /// A model estimate that has not been independently verified.
  estimated,

  /// No confidence signal was provided.
  unknown,
}

/// A generated transit route preview card.
///
/// Renders the model's provided facts by default, using the "unknown"
/// convention for any fact the model could not fill in, and self-grounds
/// against Google Places and Google Routes when [destinationQuery] and
/// [originProvider] are both available.
class TransitRoutePreview extends StatefulWidget {
  /// Creates a transit route preview.
  const TransitRoutePreview({
    required this.originLabel,
    required this.destinationLabel,
    required this.onAction,
    this.destinationQuery,
    this.modes = const [],
    this.transfers = 'unknown',
    this.travelTimeLabel = 'unknown',
    this.walkingTimeLabel = 'unknown',
    this.fareLabel = 'unknown',
    this.serviceAlerts = 'unknown',
    this.accessibilityNote,
    this.fallbackNote,
    this.confidence = BayHopConfidence.estimated,
    this.placesClient,
    this.routeClient,
    this.originProvider,
    this.now,
    super.key,
  });

  /// Parses a [TransitRoutePreview] from a generated component.
  ///
  /// [originProvider] supplies the user's live coordinate for route
  /// grounding; the catalog threads it in from the mode controller.
  factory TransitRoutePreview.fromContext(
    CatalogItemContext context, {
    LocationCoordinate? Function()? originProvider,
  }) {
    final json = json_value.map(context.data);
    return TransitRoutePreview(
      originProvider: originProvider,
      originLabel: json_value.string(json['originLabel'], 'Origin'),
      destinationLabel: json_value.string(
        json['destinationLabel'],
        'Destination',
      ),
      destinationQuery: json_value.nullableString(json['destinationQuery']),
      modes: _stringList(json['modes']).take(4).toList(growable: false),
      transfers: json_value.string(json['transfers'], 'unknown'),
      travelTimeLabel: json_value.string(json['travelTimeLabel'], 'unknown'),
      walkingTimeLabel: json_value.string(
        json['walkingTimeLabel'],
        'unknown',
      ),
      fareLabel: json_value.string(json['fareLabel'], 'unknown'),
      serviceAlerts: json_value.string(json['serviceAlerts'], 'unknown'),
      accessibilityNote: json_value.nullableString(
        json['accessibilityNote'],
      ),
      fallbackNote: json_value.nullableString(json['fallbackNote']),
      confidence: _confidenceFromJson(json['confidence']),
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

  /// Origin display label, e.g. "Home".
  final String originLabel;

  /// Destination display label, e.g. "Ferry Building".
  final String destinationLabel;

  /// Optional Google Places text query used to ground the destination.
  final String? destinationQuery;

  /// Up to four transit mode hints, e.g. `['bus', 'walk']`.
  final List<String> modes;

  /// Transfers fact, e.g. "1 transfer". Defaults to 'unknown'.
  final String transfers;

  /// Travel time fact, e.g. "42 min". Defaults to 'unknown'.
  final String travelTimeLabel;

  /// Walking time fact, e.g. "8 min". Defaults to 'unknown'.
  final String walkingTimeLabel;

  /// Fare fact, e.g. "\$2.75". Defaults to 'unknown'.
  final String fareLabel;

  /// Service alerts fact. Defaults to 'unknown'.
  final String serviceAlerts;

  /// Optional accessibility note.
  final String? accessibilityNote;

  /// Optional footer note shown when the model fell back to an estimate.
  final String? fallbackNote;

  /// How strongly this preview's facts are grounded.
  final BayHopConfidence confidence;

  /// Injectable Google Places client used for destination grounding.
  final GooglePlacesClient? placesClient;

  /// Injectable Google Routes client used for timing grounding.
  final TransitRouteClient? routeClient;

  /// Returns the user's current coordinate, or null when it is unavailable.
  final LocationCoordinate? Function()? originProvider;

  /// Returns the time used as the grounded route's departure time.
  final DateTime Function()? now;

  /// Called with the action name and payload when the user acts on this
  /// card.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<TransitRoutePreview> createState() => _TransitRoutePreviewState();
}

class _TransitRoutePreviewState extends State<TransitRoutePreview> {
  late final GooglePlacesClient _placesClient =
      widget.placesClient ?? GooglePlacesClient();
  late final TransitRouteClient _routeClient =
      widget.routeClient ?? GoogleRoutesTransitClient();

  PlaceResult? _destinationPlace;
  String? _groundedTravelTimeLabel;
  String? _groundedTransfersLabel;
  String? _groundedFareLabel;
  bool _grounded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_groundRoute());
  }

  @override
  void dispose() {
    if (widget.placesClient == null) _placesClient.close();
    if (widget.routeClient == null) _routeClient.close();
    super.dispose();
  }

  Future<void> _groundRoute() async {
    final destinationQuery = widget.destinationQuery?.trim();
    double? destinationLatitude;
    double? destinationLongitude;

    if (destinationQuery != null && destinationQuery.isNotEmpty) {
      try {
        final results = await _placesClient.searchText(
          query: destinationQuery,
          maxResultCount: 1,
        );
        if (!mounted) return;
        if (results.isNotEmpty) {
          final place = results.first;
          destinationLatitude = place.latitude;
          destinationLongitude = place.longitude;
          setState(() => _destinationPlace = place);
        }
      } on Object {
        if (!mounted) return;
      }
    }

    final origin = widget.originProvider?.call();
    if (origin == null ||
        destinationLatitude == null ||
        destinationLongitude == null) {
      return;
    }

    try {
      final journey = await _routeClient.fetchBestRoute(
        origin: origin,
        destination: LocationCoordinate(
          latitude: destinationLatitude,
          longitude: destinationLongitude,
        ),
        departureTime: (widget.now ?? DateTime.now)(),
        originName: widget.originLabel,
        destinationName: widget.destinationLabel,
      );
      if (!mounted) return;

      setState(() {
        _groundedTravelTimeLabel = '${journey.durationMinutes} min';
        _groundedTransfersLabel = switch (journey.changes) {
          0 => 'No transfers',
          1 => '1 transfer',
          final changes => '$changes transfers',
        };
        if (journey.fare.isNotEmpty) _groundedFareLabel = journey.fare;
        _grounded = true;
      });
    } on Object {
      if (!mounted) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final travelTimeLabel = _groundedTravelTimeLabel ?? widget.travelTimeLabel;
    final transfersLabel = _groundedTransfersLabel ?? widget.transfers;
    final fareLabel = _groundedFareLabel ?? widget.fareLabel;
    final confidence = _grounded ? BayHopConfidence.live : widget.confidence;
    final destinationPlace = _destinationPlace;

    final actionContext = <String, Object?>{
      'originLabel': widget.originLabel,
      'destinationLabel': widget.destinationLabel,
      'destinationQuery': widget.destinationQuery,
      if (destinationPlace != null) 'place': destinationPlace.toJson(),
      if (destinationPlace?.latitude != null)
        'latitude': destinationPlace!.latitude,
      if (destinationPlace?.longitude != null)
        'longitude': destinationPlace!.longitude,
    }..removeWhere((_, value) => value == null);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.originLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.display(size: 15),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '→',
                        style: BayHopText.mono(
                          size: 15,
                          color: BayHopColors.faint,
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        widget.destinationLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.display(size: 15),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _ConfidenceBadge(confidence: confidence),
            ],
          ),
          if (widget.modes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final mode in widget.modes) _ModeChip(mode: mode),
              ],
            ),
          ],
          const SizedBox(height: 12),
          _FactRow(
            icon: Icons.schedule_rounded,
            label: 'Travel time',
            value: travelTimeLabel,
          ),
          const SizedBox(height: 8),
          _FactRow(
            icon: Icons.swap_horiz_rounded,
            label: 'Transfers',
            value: transfersLabel,
          ),
          const SizedBox(height: 8),
          _FactRow(
            icon: Icons.directions_walk_rounded,
            label: 'Walking',
            value: widget.walkingTimeLabel,
          ),
          const SizedBox(height: 8),
          _FactRow(
            icon: Icons.payments_rounded,
            label: 'Fare',
            value: fareLabel,
          ),
          if (_isUnknownValue(widget.serviceAlerts)) ...[
            const SizedBox(height: 8),
            _FactRow(
              icon: Icons.warning_amber_rounded,
              label: 'Service alerts',
              value: widget.serviceAlerts,
            ),
          ] else ...[
            const SizedBox(height: 10),
            _ServiceAlertBanner(text: widget.serviceAlerts),
          ],
          if (widget.accessibilityNote != null) ...[
            const SizedBox(height: 8),
            _FactRow(
              icon: Icons.accessible_rounded,
              label: 'Accessibility',
              value: widget.accessibilityNote!,
            ),
          ],
          if (widget.fallbackNote != null) ...[
            const SizedBox(height: 10),
            Text(
              'Fallback: ${widget.fallbackNote}',
              style: BayHopText.body(
                size: 11.5,
                color: BayHopColors.faint,
                height: 1.3,
              ).copyWith(fontStyle: FontStyle.italic),
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              onPressed: () =>
                  widget.onAction('start_navigation', actionContext),
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Start navigation'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The visual treatment of a [GeneratedItineraryStop] on the timeline.
enum GeneratedItineraryStopKind {
  /// A generic sightseeing or activity stop.
  stop,

  /// A meal or snack stop.
  food,

  /// A rest, coffee, or breather stop.
  rest,
}

/// One stop on a [GeneratedItineraryTimeline].
class GeneratedItineraryStop {
  /// Creates a generated itinerary stop.
  const GeneratedItineraryStop({
    required this.title,
    this.placeQuery,
    this.category,
    this.durationMinutes,
    this.transitLegLabel = 'unknown',
    this.kind = GeneratedItineraryStopKind.stop,
    this.notes,
  });

  /// Parses a [GeneratedItineraryStop] from generated JSON.
  factory GeneratedItineraryStop.fromJson(JsonMap json) {
    return GeneratedItineraryStop(
      title: json_value.string(json['title'], 'Stop'),
      placeQuery: json_value.nullableString(json['placeQuery']),
      category: json_value.nullableString(json['category']),
      durationMinutes: json_value.nullableInteger(json['durationMinutes']),
      transitLegLabel: json_value.string(json['transitLegLabel'], 'unknown'),
      kind: _stopKindFromJson(json['kind']),
      notes: json_value.nullableString(json['notes']),
    );
  }

  /// The stop's display title.
  final String title;

  /// Optional Google Places text query used to enrich this stop.
  final String? placeQuery;

  /// Optional category label, e.g. "Coffee".
  final String? category;

  /// Optional estimated visit duration, in minutes.
  final int? durationMinutes;

  /// The transit leg leading into this stop. Defaults to 'unknown'.
  final String transitLegLabel;

  /// How this stop is rendered on the timeline.
  final GeneratedItineraryStopKind kind;

  /// Optional freeform note.
  final String? notes;

  /// The base action-context payload for this stop, before any place
  /// enrichment is merged in. Compatible with `ItineraryStop.fromAction`.
  JsonMap toActionContext() {
    return {
      'title': title,
      'category': category,
      'durationMinutes': durationMinutes,
      'notes': notes,
    }..removeWhere((_, value) => value == null);
  }
}

/// A generated multi-stop itinerary timeline with per-stop and bulk save
/// actions.
class GeneratedItineraryTimeline extends StatefulWidget {
  /// Creates a generated itinerary timeline.
  const GeneratedItineraryTimeline({
    required this.title,
    required this.stops,
    required this.onAction,
    this.summary,
    this.durationLabel,
    this.budgetLabel,
    this.transitHint,
    this.addAllLabel = 'Add all stops',
    this.placesClient,
    super.key,
  });

  /// Parses a [GeneratedItineraryTimeline] from a generated component.
  factory GeneratedItineraryTimeline.fromContext(CatalogItemContext context) {
    final json = json_value.map(context.data);
    return GeneratedItineraryTimeline(
      title: json_value.string(json['title'], 'Itinerary'),
      summary: json_value.nullableString(json['summary']),
      durationLabel: json_value.nullableString(json['durationLabel']),
      budgetLabel: json_value.nullableString(json['budgetLabel']),
      transitHint: json_value.nullableString(json['transitHint']),
      addAllLabel: json_value.string(json['addAllLabel'], 'Add all stops'),
      stops: [
        for (final item in json_value.mapList(json['stops']))
          GeneratedItineraryStop.fromJson(item),
      ].take(6).toList(growable: false),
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

  /// The itinerary's title.
  final String title;

  /// Optional plan overview.
  final String? summary;

  /// Optional total duration hint.
  final String? durationLabel;

  /// Optional total budget hint.
  final String? budgetLabel;

  /// Optional transit or walking hint.
  final String? transitHint;

  /// The bulk-add button label.
  final String addAllLabel;

  /// The ordered stops, 2 to 6 entries.
  final List<GeneratedItineraryStop> stops;

  /// Injectable Google Places client used for per-stop enrichment.
  final GooglePlacesClient? placesClient;

  /// Called with the action name and payload when the user acts on this
  /// card.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<GeneratedItineraryTimeline> createState() =>
      _GeneratedItineraryTimelineState();
}

class _StopEnrichment {
  const _StopEnrichment({required this.place, this.photoUri});

  final PlaceResult place;
  final Uri? photoUri;
}

class _GeneratedItineraryTimelineState
    extends State<GeneratedItineraryTimeline> {
  late final GooglePlacesClient _client =
      widget.placesClient ?? GooglePlacesClient();
  final Map<int, _StopEnrichment> _enrichments = {};

  @override
  void initState() {
    super.initState();
    unawaited(_loadEnrichments());
  }

  @override
  void dispose() {
    if (widget.placesClient == null) _client.close();
    super.dispose();
  }

  Future<void> _loadEnrichments() async {
    for (var index = 0; index < widget.stops.length; index++) {
      final stop = widget.stops[index];
      final query = (stop.placeQuery ?? stop.title).trim();
      if (query.isEmpty) continue;

      try {
        final results = await _client.searchText(
          query: query,
          maxResultCount: 1,
        );
        if (!mounted) return;
        if (results.isEmpty) continue;

        final place = results.first;
        setState(() {
          _enrichments[index] = _StopEnrichment(
            place: place,
            photoUri: _photoUriFor(place),
          );
        });
      } on Object {
        if (!mounted) return;
      }
    }
  }

  Uri? _photoUriFor(PlaceResult place) {
    final photo = place.primaryPhoto;
    if (photo == null) return null;

    return _client.photoMediaUri(photo, maxWidthPx: 160, maxHeightPx: 160);
  }

  JsonMap _enrichedActionContext(int index) {
    final stop = widget.stops[index];
    final enrichment = _enrichments[index];
    if (enrichment == null) return stop.toActionContext();

    return {
      ...stop.toActionContext(),
      ...enrichment.place.toJson(),
      'title': enrichment.place.displayName,
      'address': enrichment.place.formattedAddress,
      'category': _placeCategory(enrichment.place) ?? stop.category,
    }..removeWhere((_, value) => value == null);
  }

  String? _placeCategory(PlaceResult place) {
    if (place.types.isEmpty) return null;
    return _typeLabel(place.types.first);
  }

  @override
  Widget build(BuildContext context) {
    final metaChips = <Widget>[
      if (widget.durationLabel != null)
        _FactRow(value: widget.durationLabel!, chip: true),
      if (widget.budgetLabel != null)
        _FactRow(value: widget.budgetLabel!, chip: true),
      if (widget.transitHint != null)
        _FactRow(value: widget.transitHint!, chip: true),
    ];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.title, style: BayHopText.display(size: 18, height: 1.1)),
          if (widget.summary != null && widget.summary!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              widget.summary!,
              style: BayHopText.body(color: BayHopColors.ink2, height: 1.34),
            ),
          ],
          if (metaChips.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 7, runSpacing: 7, children: metaChips),
          ],
          const SizedBox(height: 14),
          for (var index = 0; index < widget.stops.length; index++) ...[
            if (index > 0)
              Padding(
                padding: const EdgeInsets.only(left: 38, top: 4, bottom: 4),
                child: _FactRow(
                  icon: Icons.tram_rounded,
                  label: 'transit',
                  value: widget.stops[index].transitLegLabel,
                  mono: true,
                ),
              ),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    children: [
                      _StopDisc(index: index, kind: widget.stops[index].kind),
                      if (index != widget.stops.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: BayHopColors.faintLine,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _StopContent(
                        stop: widget.stops[index],
                        enrichment: _enrichments[index],
                        actionContext: _enrichedActionContext(index),
                        onAdd: () => widget.onAction(
                          'add_itinerary_stop',
                          _enrichedActionContext(index),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => widget.onAction('add_itinerary_stops', {
                'stops': [
                  for (var i = 0; i < widget.stops.length; i++)
                    _enrichedActionContext(i),
                ],
              }),
              icon: const Icon(Icons.playlist_add_check_rounded),
              label: Text(widget.addAllLabel),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => widget.onAction('start_navigation', {
                'title': widget.title,
                'stops': [
                  for (var i = 0; i < widget.stops.length; i++)
                    _enrichedActionContext(i),
                ],
              }),
              icon: const Icon(Icons.navigation_rounded),
              label: const Text('Start navigation'),
            ),
          ),
        ],
      ),
    );
  }
}

class _StopDisc extends StatelessWidget {
  const _StopDisc({required this.index, required this.kind});

  final int index;
  final GeneratedItineraryStopKind kind;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (kind) {
      GeneratedItineraryStopKind.food => (
        BayHopColors.warn,
        Icons.restaurant_rounded,
      ),
      GeneratedItineraryStopKind.rest => (
        BayHopColors.aiBlue,
        Icons.local_cafe_rounded,
      ),
      GeneratedItineraryStopKind.stop => (BayHopColors.aiPurple, null),
    };

    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: icon != null
          ? Icon(icon, size: 14, color: Colors.white)
          : Text(
              '${index + 1}',
              style: BayHopText.mono(
                size: 11,
                weight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
    );
  }
}

class _StopContent extends StatelessWidget {
  const _StopContent({
    required this.stop,
    required this.actionContext,
    required this.onAdd,
    this.enrichment,
  });

  final GeneratedItineraryStop stop;
  final _StopEnrichment? enrichment;
  final JsonMap actionContext;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final place = enrichment?.place;
    final title = place?.displayName ?? stop.title;
    final metaParts = [
      ?stop.category,
      if (stop.durationMinutes != null) '${stop.durationMinutes} min',
    ];
    final photoUri = enrichment?.photoUri;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: BayHopText.body(weight: FontWeight.w700)),
              if (metaParts.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  metaParts.join(' · '),
                  style: BayHopText.body(
                    size: 12,
                    color: BayHopColors.muted,
                  ),
                ),
              ],
              if (stop.notes != null) ...[
                const SizedBox(height: 4),
                Text(
                  stop.notes!,
                  style: BayHopText.body(
                    size: 11.5,
                    color: BayHopColors.faint,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (photoUri != null) ...[
          const SizedBox(width: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              photoUri.toString(),
              width: 56,
              height: 56,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(width: 56, height: 56),
            ),
          ),
        ],
        const SizedBox(width: 8),
        _AddStopButton(actionContext: actionContext, onAdd: onAdd),
      ],
    );
  }
}

/// A small local add/added toggle for itinerary stops. Mirrors the shared
/// itinerary add affordance without depending on the private widget in
/// `explore_widgets.dart`.
class _AddStopButton extends StatelessWidget {
  const _AddStopButton({required this.actionContext, required this.onAdd});

  final JsonMap actionContext;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final itinerary = ItineraryScope.maybeOf(context);
    final isAdded = itinerary?.containsActionContext(actionContext) ?? false;

    return IconButton.filledTonal(
      tooltip: isAdded ? 'Added to itinerary' : 'Add stop',
      onPressed: isAdded ? null : onAdd,
      style: isAdded
          ? IconButton.styleFrom(
              backgroundColor: BayHopColors.aiPurple,
              foregroundColor: Colors.white,
            )
          : null,
      icon: Icon(isAdded ? Icons.check_rounded : Icons.add_rounded),
    );
  }
}

class _ConfidenceBadge extends StatelessWidget {
  const _ConfidenceBadge({required this.confidence});

  final BayHopConfidence confidence;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (confidence) {
      BayHopConfidence.live => (BayHopColors.good, 'Live'),
      BayHopConfidence.verified => (BayHopColors.aiBlue, 'Verified'),
      BayHopConfidence.estimated => (BayHopColors.warn, 'Estimated'),
      BayHopConfidence.unknown => (BayHopColors.muted, 'Unknown'),
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: BayHopText.body(
            size: 11.5,
            weight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({required this.mode});

  final String mode;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_modeIcon(mode), size: 14, color: BayHopColors.ink2),
          const SizedBox(width: 6),
          Text(
            _capitalize(mode),
            style: BayHopText.body(
              size: 12,
              weight: FontWeight.w600,
              color: BayHopColors.ink2,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServiceAlertBanner extends StatelessWidget {
  const _ServiceAlertBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: BayHopColors.warn.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: BayHopColors.warn.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            size: 16,
            color: BayHopColors.warn,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: BayHopText.body(
                size: 12.5,
                color: BayHopColors.warnText,
                weight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a single factual value following the "unknown" convention: a raw
/// [value] of 'unknown' (case-insensitive) always renders as muted italic
/// "Unknown" rather than being hidden. Callers omit this widget entirely for
/// fields whose raw value is null. Used as a full icon+label row, a compact
/// pill (`chip: true`), or a small monospace row (`mono: true`) so every
/// unknown-aware fact in this file shares one rendering rule.
class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.value,
    this.icon,
    this.label,
    this.mono = false,
    this.chip = false,
  });

  final String value;
  final IconData? icon;
  final String? label;
  final bool mono;
  final bool chip;

  bool get _isUnknown => _isUnknownValue(value);

  @override
  Widget build(BuildContext context) {
    final displayValue = _isUnknown ? 'Unknown' : value;
    final text = label == null ? displayValue : '$label: $displayValue';
    final baseStyle = mono
        ? BayHopText.mono(
            size: 11.5,
            color: _isUnknown ? BayHopColors.faint : BayHopColors.muted,
          )
        : BayHopText.body(
            size: 13,
            weight: FontWeight.w600,
            color: _isUnknown ? BayHopColors.faint : BayHopColors.ink2,
          );
    final style = _isUnknown
        ? baseStyle.copyWith(fontStyle: FontStyle.italic)
        : baseStyle;

    if (chip) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: BayHopColors.chipBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(text, style: style),
      );
    }

    if (icon == null) {
      return Text(text, style: style);
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: mono ? 14 : 16, color: BayHopColors.muted),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: style)),
      ],
    );
  }
}

bool _isUnknownValue(String value) => value.trim().toLowerCase() == 'unknown';

BayHopConfidence _confidenceFromJson(Object? value) {
  return switch (json_value.nullableString(value)?.toLowerCase()) {
    'live' => BayHopConfidence.live,
    'verified' => BayHopConfidence.verified,
    'unknown' => BayHopConfidence.unknown,
    _ => BayHopConfidence.estimated,
  };
}

GeneratedItineraryStopKind _stopKindFromJson(Object? value) {
  return switch (json_value.nullableString(value)?.toLowerCase()) {
    'food' => GeneratedItineraryStopKind.food,
    'rest' => GeneratedItineraryStopKind.rest,
    _ => GeneratedItineraryStopKind.stop,
  };
}

IconData _modeIcon(String mode) {
  return switch (mode.trim().toLowerCase()) {
    'train' || 'subway' || 'metro' => Icons.tram_rounded,
    'bus' => Icons.directions_bus_rounded,
    'ferry' => Icons.directions_boat_rounded,
    'walk' => Icons.directions_walk_rounded,
    _ => Icons.directions_transit_rounded,
  };
}

String _capitalize(String value) {
  if (value.isEmpty) return value;
  return '${value[0].toUpperCase()}${value.substring(1)}';
}

String _typeLabel(String type) {
  final words = type
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
  return words.join(' ');
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value) ?json_value.nullableString(item),
  ];
}
