import 'dart:async';

import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

/// An image-forward hero card introducing a city's recommendation theme.
///
/// Enriches [placeQuery] with a Google Places photo when provided (falling
/// back to the BayHop AI gradient otherwise), and prefers the live
/// weather/local-time from [ExploreContextScope] over the model-drafted
/// [contextLine]. Not tappable: this card has no action.
class ExploreHeroCard extends StatefulWidget {
  /// Creates an [ExploreHeroCard].
  const ExploreHeroCard({
    required this.city,
    required this.theme,
    this.greeting,
    this.contextLine,
    this.badges = const [],
    this.placeQuery,
    this.client,
    super.key,
  });

  /// Builds an [ExploreHeroCard] from a catalog item's JSON data.
  factory ExploreHeroCard.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return ExploreHeroCard(
      city: json_value.string(json['city'], 'Your city'),
      theme: json_value.string(json['theme']),
      greeting: json_value.nullableString(json['greeting']),
      contextLine: json_value.nullableString(json['contextLine']),
      badges: json_value
          .stringList(json['badges'])
          .take(4)
          .toList(growable: false),
      placeQuery: json_value.nullableString(json['placeQuery']),
    );
  }

  /// The city this recommendation theme is for.
  final String city;

  /// A one-sentence recommendation theme.
  final String theme;

  /// An optional short greeting shown above [city].
  final String? greeting;

  /// A model-drafted weather/time line, overwritten by live values when an
  /// [ExploreContextScope] is available.
  final String? contextLine;

  /// Up to four short badge labels overlaid on the header photo.
  final List<String> badges;

  /// A Google Places text-search query used to enrich the header photo.
  final String? placeQuery;

  /// Injectable Places client, mainly for tests.
  final GooglePlacesClient? client;

  @override
  State<ExploreHeroCard> createState() => _ExploreHeroCardState();
}

class _ExploreHeroCardState extends State<ExploreHeroCard> {
  late final GooglePlacesClient _client = widget.client ?? GooglePlacesClient();
  Uri? _photoUri;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPhoto());
  }

  @override
  void didUpdateWidget(covariant ExploreHeroCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeQuery != widget.placeQuery) {
      _photoUri = null;
      unawaited(_loadPhoto());
    }
  }

  @override
  void dispose() {
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _loadPhoto() async {
    final placeQuery = widget.placeQuery?.trim();
    if (placeQuery == null || placeQuery.isEmpty) return;

    try {
      final results = await _client.searchText(
        query: placeQuery,
        maxResultCount: 1,
      );
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
      if (results.isEmpty) return;

      final photo = results.first.primaryPhoto;
      if (photo == null) return;
      setState(() {
        _photoUri = _client.photoMediaUri(
          photo,
          maxWidthPx: 1200,
          maxHeightPx: 720,
        );
      });
    } on Object {
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final contextLine = _liveContextLine(context) ?? widget.contextLine;

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        width: double.infinity,
        height: 240,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExploreNetworkImage(
              imageUrl: _photoUri?.toString(),
              fallbackImageUrl: null,
              fallbackIcon: Icons.travel_explore_rounded,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.06),
                    Colors.black.withValues(alpha: 0.74),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.badges.isNotEmpty)
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        for (final badge in widget.badges)
                          _HeroBadgeChip(label: badge),
                      ],
                    ),
                  const Spacer(),
                  if (widget.greeting != null) ...[
                    Text(
                      widget.greeting!,
                      style: BayHopText.body(
                        size: 13,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Text(
                    widget.city,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: BayHopText.display(
                      size: 26,
                      color: Colors.white,
                      height: 1.05,
                    ),
                  ),
                  if (widget.theme.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      widget.theme,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: BayHopText.body(
                        color: Colors.white.withValues(alpha: 0.9),
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (contextLine != null) ...[
                    const SizedBox(height: 12),
                    _LiveContextStrip(text: contextLine),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Composes `'<weather> · <weekday HH:MM local>'` from the live
  /// [ExploreContextScope], or returns null when no scope (or no live
  /// weather/time) is available so the caller falls back to
  /// [ExploreHeroCard.contextLine].
  String? _liveContextLine(BuildContext context) {
    final controller = ExploreContextScope.maybeOf(context);
    if (controller == null) return null;

    final weatherLabel = controller.weather?.promptLabel;
    final localTime = controller.cityLocalTime;
    if (weatherLabel == null && localTime == null) return null;

    return [
      ?weatherLabel,
      if (localTime != null) _formatLocalDayTime(localTime),
    ].join(' · ');
  }
}

class _HeroBadgeChip extends StatelessWidget {
  const _HeroBadgeChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BayHopText.body(
          size: 11.5,
          weight: FontWeight.w800,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _LiveContextStrip extends StatelessWidget {
  const _LiveContextStrip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wb_sunny_rounded, size: 13, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: BayHopText.body(
                size: 11.5,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How grounded a generated card's facts are.
enum _Confidence { live, verified, estimated, unknown }

_Confidence _confidenceFromString(String value) {
  return switch (value.trim().toLowerCase()) {
    'live' => _Confidence.live,
    'verified' => _Confidence.verified,
    'unknown' => _Confidence.unknown,
    _ => _Confidence.estimated,
  };
}

/// A small dot + label marking how grounded a card's facts are. Shared by
/// [GeneratedExperienceCard] and [PlaceStoryCard].
class _ConfidenceBadge extends StatelessWidget {
  const _ConfidenceBadge({required this.confidence});

  final _Confidence confidence;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (confidence) {
      _Confidence.live => (BayHopColors.good, 'Live'),
      _Confidence.verified => (BayHopColors.aiBlue, 'Verified'),
      _Confidence.estimated => (BayHopColors.warn, 'Estimated'),
      _Confidence.unknown => (BayHopColors.muted, 'Unknown'),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: BayHopText.body(
              size: 10.5,
              weight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders a fact's value, replacing it with a muted italic `Unknown` (never
/// hidden, never bold) when the model marked it `'unknown'`. Shared by
/// [GeneratedExperienceCard] and [PlaceStoryCard].
class _FactValue extends StatelessWidget {
  const _FactValue(this.value, {this.style});

  final String value;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? BayHopText.body(size: 12.5, color: BayHopColors.ink2);
    if (value.trim().toLowerCase() != 'unknown') {
      return Text(value, style: base);
    }

    return Text(
      'Unknown',
      style: base.copyWith(
        color: BayHopColors.muted,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

/// A small icon + fact value used in [GeneratedExperienceCard]'s meta row.
class _FactRow extends StatelessWidget {
  const _FactRow({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: BayHopColors.muted),
        const SizedBox(width: 4),
        _FactValue(
          value,
          style: BayHopText.body(
            size: 12,
            weight: FontWeight.w600,
            color: BayHopColors.ink2,
          ),
        ),
      ],
    );
  }
}

/// The workhorse experience-recommendation card: a drill-down suggestion
/// with an optional photo, "why recommended" reasoning, and quick facts.
class GeneratedExperienceCard extends StatefulWidget {
  /// Creates a [GeneratedExperienceCard].
  const GeneratedExperienceCard({
    required this.title,
    required this.description,
    required this.query,
    required this.onAction,
    this.theme,
    this.whyRecommended,
    this.durationLabel,
    this.transitDifficulty,
    this.walkingLabel,
    this.budgetLabel,
    this.bestTime,
    this.confidence = 'estimated',
    this.placeQuery,
    this.actionName = 'open_experience',
    this.client,
    super.key,
  });

  /// Builds a [GeneratedExperienceCard] from a catalog item's JSON data.
  factory GeneratedExperienceCard.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return GeneratedExperienceCard(
      title: json_value.string(json['title'], 'Experience'),
      description: json_value.string(json['description']),
      query: json_value.string(json['query']),
      theme: json_value.nullableString(json['theme']),
      whyRecommended: json_value.nullableString(json['whyRecommended']),
      durationLabel: json_value.nullableString(json['durationLabel']),
      transitDifficulty: json_value.nullableString(json['transitDifficulty']),
      walkingLabel: json_value.nullableString(json['walkingLabel']),
      budgetLabel: json_value.nullableString(json['budgetLabel']),
      bestTime: json_value.nullableString(json['bestTime']),
      confidence: json_value.string(json['confidence'], 'estimated'),
      placeQuery: json_value.nullableString(json['placeQuery']),
      actionName: json_value.string(json['actionName'], 'open_experience'),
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

  /// The experience's title.
  final String title;

  /// A short description of the experience.
  final String description;

  /// The drill-down request sent when the card is tapped.
  final String query;

  /// A short theme label shown as a chip next to the title.
  final String? theme;

  /// A one-sentence reason this experience was recommended.
  final String? whyRecommended;

  /// A short duration label, e.g. `2-3 hrs`.
  final String? durationLabel;

  /// Transit difficulty: `easy`, `moderate`, `hard`, or `unknown`.
  final String? transitDifficulty;

  /// A short walking-distance label.
  final String? walkingLabel;

  /// A short budget label, overwritten by enrichment when null or unknown.
  final String? budgetLabel;

  /// A short best-time-to-visit label.
  final String? bestTime;

  /// How grounded these facts are: `live`, `verified`, `estimated`, or
  /// `unknown`.
  final String confidence;

  /// A Google Places text-search query used to enrich the card.
  final String? placeQuery;

  /// The action name dispatched when the card is tapped.
  final String actionName;

  /// Injectable Places client, mainly for tests.
  final GooglePlacesClient? client;

  /// Called with the action name and its context when the card is tapped.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<GeneratedExperienceCard> createState() =>
      _GeneratedExperienceCardState();
}

class _GeneratedExperienceCardState extends State<GeneratedExperienceCard> {
  late final GooglePlacesClient _client = widget.client ?? GooglePlacesClient();
  _ExperiencePlaceEnrichment? _enrichment;

  @override
  void initState() {
    super.initState();
    unawaited(_loadEnrichment());
  }

  @override
  void didUpdateWidget(covariant GeneratedExperienceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeQuery != widget.placeQuery) {
      _enrichment = null;
      unawaited(_loadEnrichment());
    }
  }

  @override
  void dispose() {
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _loadEnrichment() async {
    final placeQuery = widget.placeQuery?.trim();
    if (placeQuery == null || placeQuery.isEmpty) return;

    try {
      final results = await _client.searchText(
        query: placeQuery,
        maxResultCount: 1,
      );
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
      if (results.isEmpty) return;

      final place = results.first;
      final photo = place.primaryPhoto;
      setState(() {
        _enrichment = _ExperiencePlaceEnrichment(
          place: place,
          photoUri: photo == null
              ? null
              : _client.photoMediaUri(photo, maxWidthPx: 320),
        );
      });
    } on Object {
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final placeQuery = widget.placeQuery?.trim();
    final hasPlaceQuery = placeQuery != null && placeQuery.isNotEmpty;
    final confidence = _confidenceFromString(widget.confidence);
    final budget = _resolvedBudget();
    final transitDisplay = widget.transitDifficulty == null
        ? null
        : _titleCase(widget.transitDifficulty!);

    final facts = <Widget>[
      if (widget.durationLabel != null)
        _FactRow(icon: Icons.schedule_rounded, value: widget.durationLabel!),
      if (transitDisplay != null)
        _FactRow(icon: Icons.tram_rounded, value: transitDisplay),
      if (widget.walkingLabel != null)
        _FactRow(
          icon: Icons.directions_walk_rounded,
          value: widget.walkingLabel!,
        ),
      if (budget != null) _FactRow(icon: Icons.payments_rounded, value: budget),
      if (widget.bestTime != null)
        _FactRow(icon: Icons.access_time_rounded, value: widget.bestTime!),
    ];

    final actionContext = <String, Object?>{
      'title': widget.title,
      'query': widget.query,
      'theme': widget.theme,
      'placeQuery': placeQuery,
      'whyRecommended': widget.whyRecommended,
      if (_enrichment != null) 'place': _enrichment!.place.toJson(),
    }..removeWhere((_, value) => value == null);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => widget.onAction(widget.actionName, actionContext),
        child: Stack(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15),
              decoration: bayHopCardDecoration(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasPlaceQuery) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 96,
                        height: 96,
                        child: ExploreNetworkImage(
                          imageUrl: _enrichment?.photoUri?.toString(),
                          fallbackImageUrl: null,
                          semanticLabel: widget.title,
                          fallbackIcon: Icons.explore_rounded,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(right: 60),
                          child: Text(
                            widget.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: BayHopText.display(size: 17),
                          ),
                        ),
                        if (widget.theme != null) ...[
                          const SizedBox(height: 6),
                          BayHopChip(label: widget.theme!),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          widget.description,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: BayHopText.body(
                            color: BayHopColors.ink2,
                            height: 1.32,
                          ),
                        ),
                        if (widget.whyRecommended != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.auto_awesome_rounded,
                                size: 14,
                                color: BayHopColors.aiPurple,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  widget.whyRecommended!,
                                  style:
                                      BayHopText.body(
                                        size: 12.5,
                                        color: BayHopColors.ink2,
                                        height: 1.3,
                                      ).copyWith(
                                        fontStyle: FontStyle.italic,
                                      ),
                                ),
                              ),
                            ],
                          ),
                        ],
                        if (facts.isNotEmpty) ...[
                          const SizedBox(height: 9),
                          Wrap(spacing: 12, runSpacing: 6, children: facts),
                        ],
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            IconButton(
                              tooltip: 'Save to itinerary',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              color: BayHopColors.muted,
                              onPressed: () => widget.onAction(
                                'save_experience',
                                actionContext,
                              ),
                              icon: const Icon(Icons.bookmark_add_outlined),
                            ),
                            IconButton(
                              tooltip: 'Share',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              color: BayHopColors.muted,
                              onPressed: () => widget.onAction('share', {
                                ...actionContext,
                                'description': widget.description,
                              }),
                              icon: const Icon(Icons.ios_share_rounded),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: _ConfidenceBadge(confidence: confidence),
            ),
          ],
        ),
      ),
    );
  }

  String? _resolvedBudget() {
    final modelBudget = widget.budgetLabel;
    final isUnknown =
        modelBudget == null || modelBudget.trim().toLowerCase() == 'unknown';
    if (!isUnknown) return modelBudget;

    final enrichedBudget = _enrichment?.place.toCardData().priceLabel;
    return enrichedBudget ?? modelBudget;
  }
}

class _ExperiencePlaceEnrichment {
  const _ExperiencePlaceEnrichment({required this.place, this.photoUri});

  final PlaceResult place;
  final Uri? photoUri;
}

/// A single-place spotlight card: narrative copy, quick facts pulled from
/// Google Places, and save/share actions.
class PlaceStoryCard extends StatefulWidget {
  /// Creates a [PlaceStoryCard].
  const PlaceStoryCard({
    required this.title,
    required this.placeQuery,
    required this.story,
    required this.onAction,
    this.whatToNotice,
    this.whoWouldLikeIt,
    this.nearestStop,
    this.weatherFit,
    this.nearbyPairings = const [],
    this.budgetLabel,
    this.confidence = 'estimated',
    this.client,
    super.key,
  });

  /// Builds a [PlaceStoryCard] from a catalog item's JSON data.
  factory PlaceStoryCard.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return PlaceStoryCard(
      title: json_value.string(json['title'], 'Place'),
      placeQuery: json_value.string(json['placeQuery']),
      story: json_value.string(json['story']),
      whatToNotice: json_value.nullableString(json['whatToNotice']),
      whoWouldLikeIt: json_value.nullableString(json['whoWouldLikeIt']),
      nearestStop: json_value.nullableString(json['nearestStop']),
      weatherFit: json_value.nullableString(json['weatherFit']),
      nearbyPairings: json_value
          .stringList(
            json['nearbyPairings'],
          )
          .take(3)
          .toList(growable: false),
      budgetLabel: json_value.nullableString(json['budgetLabel']),
      confidence: json_value.string(json['confidence'], 'estimated'),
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

  /// The place's title.
  final String title;

  /// A Google Places text-search query used to enrich this card.
  final String placeQuery;

  /// The narrative story paragraph.
  final String story;

  /// A short note on what to notice at the place.
  final String? whatToNotice;

  /// A short note on who would like this place.
  final String? whoWouldLikeIt;

  /// The nearest transit stop, subject to the "unknown" convention.
  final String? nearestStop;

  /// How well the place suits the current weather.
  final String? weatherFit;

  /// Up to three nearby places that pair well with this one.
  final List<String> nearbyPairings;

  /// A short budget label.
  final String? budgetLabel;

  /// How grounded these facts are: `live`, `verified`, `estimated`, or
  /// `unknown`.
  final String confidence;

  /// Injectable Places client, mainly for tests.
  final GooglePlacesClient? client;

  /// Called with the action name and its context for save/share/pairings.
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<PlaceStoryCard> createState() => _PlaceStoryCardState();
}

class _PlaceStoryCardState extends State<PlaceStoryCard> {
  late final GooglePlacesClient _client = widget.client ?? GooglePlacesClient();
  _StoryPlaceEnrichment? _enrichment;

  @override
  void initState() {
    super.initState();
    unawaited(_loadEnrichment());
  }

  @override
  void didUpdateWidget(covariant PlaceStoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeQuery != widget.placeQuery) {
      _enrichment = null;
      unawaited(_loadEnrichment());
    }
  }

  @override
  void dispose() {
    if (widget.client == null) _client.close();
    super.dispose();
  }

  Future<void> _loadEnrichment() async {
    final placeQuery = widget.placeQuery.trim();
    if (placeQuery.isEmpty) return;

    try {
      final results = await _client.searchText(
        query: placeQuery,
        maxResultCount: 1,
      );
      if (!mounted || widget.placeQuery.trim() != placeQuery) return;
      if (results.isEmpty) return;

      final place = results.first;
      final photo = place.primaryPhoto;
      setState(() {
        _enrichment = _StoryPlaceEnrichment(
          place: place,
          photoUri: photo == null
              ? null
              : _client.photoMediaUri(
                  photo,
                  maxWidthPx: 800,
                  maxHeightPx: 480,
                ),
        );
      });
    } on Object {
      if (!mounted || widget.placeQuery.trim() != placeQuery) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = _enrichment?.place;
    final ratingLabel = place?.toCardData().ratingLabel;
    final openLabel = switch (place?.openNow) {
      true => 'Open now',
      false => 'Closed',
      null => null,
    };
    final todayHours = _todayHours(place);

    final chips = <Widget>[
      if (ratingLabel != null) _StoryChip(value: ratingLabel),
      if (openLabel != null)
        _StoryChip(
          value: openLabel,
          color: place?.openNow == true ? BayHopColors.good : BayHopColors.warn,
        ),
      if (widget.budgetLabel != null) _StoryChip(value: widget.budgetLabel!),
    ];

    return Container(
      width: double.infinity,
      decoration: bayHopCardDecoration(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            height: 180,
            child: ExploreNetworkImage(
              imageUrl: _enrichment?.photoUri?.toString(),
              fallbackImageUrl: null,
              semanticLabel: widget.title,
              fallbackIcon: Icons.photo_camera_back_rounded,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(15),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(widget.title, style: BayHopText.display()),
                    ),
                    const SizedBox(width: 8),
                    _ConfidenceBadge(
                      confidence: _confidenceFromString(widget.confidence),
                    ),
                  ],
                ),
                if (chips.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 7, runSpacing: 7, children: chips),
                ],
                const SizedBox(height: 10),
                Text(
                  widget.story,
                  style: BayHopText.body(
                    color: BayHopColors.ink2,
                    height: 1.4,
                  ),
                ),
                if (widget.whatToNotice != null) ...[
                  const SizedBox(height: 12),
                  _LabeledSection(
                    label: 'WHAT TO NOTICE',
                    value: widget.whatToNotice!,
                  ),
                ],
                if (widget.whoWouldLikeIt != null) ...[
                  const SizedBox(height: 12),
                  _LabeledSection(
                    label: "WHO IT'S FOR",
                    value: widget.whoWouldLikeIt!,
                  ),
                ],
                if (widget.nearestStop != null) ...[
                  const SizedBox(height: 12),
                  _LabeledSection(
                    label: 'NEAREST TRANSIT STOP',
                    value: widget.nearestStop!,
                  ),
                ],
                if (widget.weatherFit != null) ...[
                  const SizedBox(height: 12),
                  _LabeledSection(
                    label: 'WEATHER FIT',
                    value: widget.weatherFit!,
                  ),
                ],
                if (todayHours != null) ...[
                  const SizedBox(height: 12),
                  _LabeledSection(label: 'HOURS', value: todayHours),
                ],
                if (place?.wheelchairAccessibleEntrance == true) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(
                        Icons.accessible_rounded,
                        size: 15,
                        color: BayHopColors.aiBlue,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Step-free entrance',
                        style: BayHopText.body(
                          size: 12.5,
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
                if (widget.nearbyPairings.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'PAIRS WELL WITH',
                    style: BayHopText.body(
                      size: 10.5,
                      weight: FontWeight.w800,
                      color: BayHopColors.faint,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final pairing in widget.nearbyPairings)
                        ActionChip(
                          label: Text(pairing),
                          onPressed: () => widget.onAction('open_place', {
                            'query':
                                'Tell me about $pairing near ${widget.title}',
                            'placeQuery': pairing,
                          }),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => widget.onAction(
                        'add_itinerary_stop',
                        _saveContext(),
                      ),
                      icon: const Icon(Icons.bookmark_add_rounded, size: 18),
                      label: const Text('Save'),
                    ),
                    const SizedBox(width: 4),
                    TextButton.icon(
                      onPressed: () => widget.onAction('share', {
                        'title': widget.title,
                        'story': widget.story,
                        'placeQuery': widget.placeQuery,
                      }),
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: const Text('Share'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String? _todayHours(PlaceResult? place) {
    final descriptions = place?.weekdayDescriptions ?? const [];
    if (descriptions.isEmpty) return null;

    final index = DateTime.now().weekday - 1;
    if (index < 0 || index >= descriptions.length) return null;
    return descriptions[index];
  }

  JsonMap _saveContext() {
    final place = _enrichment?.place;
    return <String, Object?>{
      'title': place?.displayName ?? widget.title,
      'placeQuery': widget.placeQuery,
      if (place != null) ...place.toJson(),
      if (place != null) 'category': _placeCategoryLabel(place),
    }..removeWhere((_, value) => value == null);
  }
}

class _StoryPlaceEnrichment {
  const _StoryPlaceEnrichment({required this.place, this.photoUri});

  final PlaceResult place;
  final Uri? photoUri;
}

class _StoryChip extends StatelessWidget {
  const _StoryChip({required this.value, this.color});

  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: BayHopColors.chipBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: _FactValue(
        value,
        style: BayHopText.body(
          size: 12,
          weight: FontWeight.w700,
          color: color ?? BayHopColors.ink2,
        ),
      ),
    );
  }
}

class _LabeledSection extends StatelessWidget {
  const _LabeledSection({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: BayHopText.body(
            size: 10.5,
            weight: FontWeight.w800,
            color: BayHopColors.faint,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 4),
        _FactValue(
          value,
          style: BayHopText.body(
            size: 13,
            color: BayHopColors.ink2,
            height: 1.3,
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// JSON + small formatting helpers (unchanged behavior).
// ---------------------------------------------------------------------------

const List<String> _weekdayAbbreviations = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

String _formatLocalDayTime(DateTime time) {
  final hour = time.hour.toString().padLeft(2, '0');
  final minute = time.minute.toString().padLeft(2, '0');
  return '${_weekdayAbbreviations[time.weekday - 1]} $hour:$minute';
}

String _titleCase(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return trimmed;
  return '${trimmed[0].toUpperCase()}${trimmed.substring(1).toLowerCase()}';
}

String? _placeCategoryLabel(PlaceResult place) {
  if (place.types.isEmpty) return null;
  return _typeLabel(place.types.first);
}

String _typeLabel(String type) {
  final words = type
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}');
  return words.join(' ');
}
