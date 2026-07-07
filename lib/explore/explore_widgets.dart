import 'dart:async';

import 'package:bayhop/explore/explore_image_resolver.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

enum _MosaicTileDensity { featured, regular, compact }

class _BentoStack extends StatelessWidget {
  const _BentoStack({required this.children});

  final List<_BentoStackItem> children;

  @override
  Widget build(BuildContext context) {
    const spacing = 8.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        return Stack(
          children: [
            for (final item in children)
              Positioned(
                left: item.slot.left * constraints.maxWidth,
                top: item.slot.top * constraints.maxHeight,
                width: item.slot.width * constraints.maxWidth,
                height: item.slot.height * constraints.maxHeight,
                child: Padding(
                  padding: EdgeInsets.only(
                    left: item.slot.left == 0 ? 0 : spacing / 2,
                    top: item.slot.top == 0 ? 0 : spacing / 2,
                    right: item.slot.right >= 0.999 ? 0 : spacing / 2,
                    bottom: item.slot.bottom >= 0.999 ? 0 : spacing / 2,
                  ),
                  child: item.child,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _BentoStackItem {
  const _BentoStackItem({
    required this.slot,
    required this.child,
  });

  final _BentoSlot slot;
  final Widget child;
}

class _BentoSlot {
  const _BentoSlot({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
}

List<_BentoSlot> _bentoSlotsFor(int count) {
  return switch (count) {
    1 => const [
      _BentoSlot(left: 0, top: 0, width: 1, height: 1),
    ],
    2 => const [
      _BentoSlot(left: 0, top: 0, width: 0.58, height: 1),
      _BentoSlot(left: 0.58, top: 0, width: 0.42, height: 1),
    ],
    3 => const [
      _BentoSlot(left: 0, top: 0, width: 0.58, height: 1),
      _BentoSlot(left: 0.58, top: 0, width: 0.42, height: 0.5),
      _BentoSlot(left: 0.58, top: 0.5, width: 0.42, height: 0.5),
    ],
    4 => const [
      _BentoSlot(left: 0, top: 0, width: 0.58, height: 0.64),
      _BentoSlot(left: 0.58, top: 0, width: 0.42, height: 0.64),
      _BentoSlot(left: 0, top: 0.64, width: 0.34, height: 0.36),
      _BentoSlot(left: 0.34, top: 0.64, width: 0.66, height: 0.36),
    ],
    _ => const [
      _BentoSlot(left: 0, top: 0, width: 0.5, height: 1),
      _BentoSlot(left: 0.5, top: 0, width: 0.25, height: 0.5),
      _BentoSlot(left: 0.75, top: 0, width: 0.25, height: 0.5),
      _BentoSlot(left: 0.5, top: 0.5, width: 0.25, height: 0.5),
      _BentoSlot(left: 0.75, top: 0.5, width: 0.25, height: 0.5),
    ],
  };
}

double _placeMosaicAspectRatio(int count) {
  return switch (count) {
    1 => 1.6,
    2 => 2.05,
    3 => 1.6,
    4 => 1.45,
    5 => 1.55,
    _ => 1.55,
  };
}

_MosaicTileDensity _mosaicTileDensity(int index, int count) {
  if (index == 0) return _MosaicTileDensity.featured;
  if (count == 4 && index >= 2) return _MosaicTileDensity.compact;
  if (count >= 5 && index > 0) return _MosaicTileDensity.compact;
  return _MosaicTileDensity.regular;
}

class ExplorerOptionCard extends StatefulWidget {
  const ExplorerOptionCard({
    required this.title,
    required this.query,
    required this.onAction,
    this.subtitle = '',
    this.description = '',
    this.badge,
    this.actionName = 'explore_option',
    this.category,
    this.durationMinutes,
    this.distanceLabel,
    this.priceLabel,
    this.imageUrl,
    this.imageAltText,
    this.placeQuery,
    this.client,
    super.key,
  });

  factory ExplorerOptionCard.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return ExplorerOptionCard(
      title: json_value.trimmedString(json['title'], 'Explore option'),
      subtitle: json_value.trimmedString(json['subtitle']),
      description: json_value.trimmedString(json['description']),
      badge: _nullableString(json['badge']),
      query: json_value.trimmedString(json['query']),
      actionName: json_value.trimmedString(
        json['actionName'],
        'explore_option',
      ),
      category: _nullableString(json['category']),
      durationMinutes: json_value.nullableInteger(json['durationMinutes']),
      distanceLabel: _nullableString(json['distanceLabel']),
      priceLabel: _nullableString(json['priceLabel']),
      imageUrl: _nullableString(json['imageUrl']),
      imageAltText: _nullableString(json['imageAltText']),
      placeQuery: _nullableString(json['placeQuery']),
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

  final String title;
  final String subtitle;
  final String description;
  final String? badge;
  final String query;
  final String actionName;
  final String? category;
  final int? durationMinutes;
  final String? distanceLabel;
  final String? priceLabel;
  final String? imageUrl;
  final String? imageAltText;
  final String? placeQuery;
  final GooglePlacesClient? client;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<ExplorerOptionCard> createState() => _ExplorerOptionCardState();
}

class _ExplorerOptionCardState extends State<ExplorerOptionCard>
    with PlacesClientResolver<ExplorerOptionCard> {
  _OptionPlaceEnrichment? _enrichment;

  @override
  GooglePlacesClient? get widgetPlacesClient => widget.client;

  @override
  void onPlacesClientReady() => unawaited(_loadEnrichment());

  @override
  void didUpdateWidget(covariant ExplorerOptionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.placeQuery != widget.placeQuery) {
      _enrichment = null;
      unawaited(_loadEnrichment());
    }
  }

  Future<void> _loadEnrichment() async {
    final placeQuery = widget.placeQuery?.trim();
    if (placeQuery == null || placeQuery.isEmpty) return;

    try {
      final results = await placesClient.searchText(
        query: placeQuery,
        maxResultCount: 1,
      );
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
      if (results.isEmpty) return;

      final place = results.first;
      setState(() {
        _enrichment = _OptionPlaceEnrichment(
          place: place,
          photoUri: _photoUriFor(place),
        );
      });
    } on Object {
      if (!mounted || widget.placeQuery?.trim() != placeQuery) return;
    }
  }

  Uri? _photoUriFor(PlaceResult place) {
    final photo = place.primaryPhoto;
    if (photo == null) return null;

    return placesClient.photoMediaUri(photo, maxWidthPx: 320);
  }

  @override
  Widget build(BuildContext context) {
    final placeQuery = widget.placeQuery?.trim();
    final hasPlaceQuery = placeQuery != null && placeQuery.isNotEmpty;
    final imageUrl = hasPlaceQuery
        ? _enrichment?.photoUri?.toString()
        : widget.imageUrl;
    final durationLabel = switch (widget.durationMinutes) {
      final minutes? when minutes > 0 => '$minutes min',
      _ => null,
    };
    final details = [
      ?widget.distanceLabel,
      ?widget.priceLabel,
      ?durationLabel,
    ];
    final actionContext = <String, Object?>{
      'title': _enrichment?.place.displayName ?? widget.title,
      'query': widget.query,
      'description': widget.description.isEmpty ? null : widget.description,
      'category': widget.category ?? widget.badge,
      'durationMinutes': widget.durationMinutes,
      'distanceLabel': widget.distanceLabel,
      'priceLabel': widget.priceLabel,
      'placeQuery': hasPlaceQuery ? placeQuery : null,
      if (!hasPlaceQuery) 'imageUrl': widget.imageUrl,
      if (_enrichment != null) 'place': _enrichment!.place.toJson(),
    }..removeWhere((_, value) => value == null);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => widget.onAction(widget.actionName, actionContext),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(15),
          decoration: bayHopCardDecoration(),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _ExplorerOptionVisual(
                imageUrl: imageUrl,
                imageAltText: widget.imageAltText,
                fallbackImageUrl: hasPlaceQuery
                    ? null
                    : _fallbackImageUrlFor([
                        widget.title,
                        widget.subtitle,
                        widget.description,
                        widget.badge,
                        widget.category,
                      ]),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: BayHopText.body(
                              size: 15,
                              weight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (widget.badge != null) ...[
                          const SizedBox(width: 8),
                          BayHopChip(label: widget.badge!),
                        ],
                      ],
                    ),
                    if (widget.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        widget.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.body(
                          size: 12.5,
                          color: BayHopColors.muted,
                          height: 1.25,
                        ),
                      ),
                    ],
                    if (widget.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        widget.description,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: BayHopText.body(
                          size: 12.5,
                          color: BayHopColors.ink2,
                          height: 1.3,
                        ),
                      ),
                    ],
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final label in details) BayHopChip(label: label),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: BayHopColors.faint,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionPlaceEnrichment {
  const _OptionPlaceEnrichment({
    required this.place,
    this.photoUri,
  });

  final PlaceResult place;
  final Uri? photoUri;
}

class _ExplorerOptionVisual extends StatelessWidget {
  const _ExplorerOptionVisual({
    required this.imageUrl,
    required this.imageAltText,
    required this.fallbackImageUrl,
  });

  final String? imageUrl;
  final String? imageAltText;
  final String? fallbackImageUrl;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 74,
        height: 74,
        child: ExploreNetworkImage(
          imageUrl: imageUrl,
          fallbackImageUrl: fallbackImageUrl,
          semanticLabel: imageAltText,
          fallbackIcon: Icons.explore_rounded,
          logicalWidth: 74,
          logicalHeight: 74,
        ),
      ),
    );
  }
}

class _ExploreVisualFallback extends StatelessWidget {
  const _ExploreVisualFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: BayHopColors.aiGradient),
      child: Center(
        child: Icon(
          icon,
          color: Colors.white,
          size: 26,
        ),
      ),
    );
  }
}

/// A guarded network image for explore cards: renders [imageUrl] when it
/// passes the explore URL blocklist, falls back to [fallbackImageUrl], and
/// finally to an icon placeholder. Shared by all photo-bearing explore cards.
class ExploreNetworkImage extends StatelessWidget {
  const ExploreNetworkImage({
    required this.imageUrl,
    required this.fallbackImageUrl,
    required this.fallbackIcon,
    this.semanticLabel,
    this.logicalWidth,
    this.logicalHeight,
    super.key,
  });

  final String? imageUrl;
  final String? fallbackImageUrl;
  final IconData fallbackIcon;
  final String? semanticLabel;

  /// The logical width of the box this image renders into, used to compute
  /// a DPR-aware `cacheWidth`/`cacheHeight` so decoding doesn't happen at
  /// full source resolution. Leave null when the box size isn't known.
  final double? logicalWidth;

  /// The logical height of the box this image renders into. See
  /// [logicalWidth].
  final double? logicalHeight;

  @override
  Widget build(BuildContext context) {
    final primaryUrl = _usableImageUrl(imageUrl);
    if (primaryUrl != null) {
      return _networkImage(
        context,
        primaryUrl,
        fallbackUrl: _usableImageUrl(fallbackImageUrl),
      );
    }

    final fallbackUrl = _usableImageUrl(fallbackImageUrl);
    if (fallbackUrl != null) {
      return _networkImage(context, fallbackUrl);
    }

    return _ExploreVisualFallback(icon: fallbackIcon);
  }

  Widget _networkImage(
    BuildContext context,
    String url, {
    String? fallbackUrl,
  }) {
    final (cacheWidth, cacheHeight) = _cacheDimensionsFor(context);
    return Image.network(
      url,
      fit: BoxFit.cover,
      semanticLabel: semanticLabel,
      cacheWidth: cacheWidth,
      cacheHeight: cacheHeight,
      errorBuilder: (_, _, _) {
        if (fallbackUrl != null && fallbackUrl != url) {
          return _networkImage(context, fallbackUrl);
        }
        return _ExploreVisualFallback(icon: fallbackIcon);
      },
    );
  }

  /// Only the larger dimension is set (the other is left null) so
  /// [BoxFit.cover] can still scale the decoded image proportionally.
  (int?, int?) _cacheDimensionsFor(BuildContext context) {
    final width = logicalWidth;
    final height = logicalHeight;
    if (width == null && height == null) return (null, null);

    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    if (width != null && (height == null || width >= height)) {
      return ((width * devicePixelRatio).round(), null);
    }
    return (null, (height! * devicePixelRatio).round());
  }
}

enum ExplorePlaceSearchLayout { list, carousel, mosaic }

class ExplorePlaceSearch extends StatefulWidget {
  const ExplorePlaceSearch({
    required this.title,
    required this.onAction,
    this.query = '',
    this.layout = ExplorePlaceSearchLayout.list,
    this.includedType,
    this.latitude,
    this.longitude,
    this.radiusMeters,
    this.maxResultCount = 4,
    this.client,
    super.key,
  });

  factory ExplorePlaceSearch.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return ExplorePlaceSearch(
      title: json_value.trimmedString(json['title'], 'Places'),
      query: json_value.trimmedString(json['query']),
      layout: _placeSearchLayout(json['layout']),
      includedType: _nullableString(json['includedType']),
      latitude: _nullableDouble(json['latitude']),
      longitude: _nullableDouble(json['longitude']),
      radiusMeters: _nullableDouble(json['radiusMeters']),
      maxResultCount: json_value
          .integer(json['maxResultCount'], fallback: 4)
          .clamp(1, 8),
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

  final String title;
  final String query;
  final ExplorePlaceSearchLayout layout;
  final String? includedType;
  final double? latitude;
  final double? longitude;
  final double? radiusMeters;
  final int maxResultCount;
  final GooglePlacesClient? client;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<ExplorePlaceSearch> createState() => _ExplorePlaceSearchState();
}

class _ExplorePlaceSearchState extends State<ExplorePlaceSearch>
    with PlacesClientResolver<ExplorePlaceSearch> {
  MapPlaceOverlayController? _placeOverlayController;
  List<PlaceResult> _results = const [];
  Object? _error;
  bool _loading = true;

  @override
  GooglePlacesClient? get widgetPlacesClient => widget.client;

  @override
  void onPlacesClientReady() => unawaited(_load());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextController = MapPlaceOverlayScope.maybeOf(context);
    if (nextController == _placeOverlayController) return;

    _placeOverlayController = nextController;
    if (!_loading && _error == null) {
      _publishSearchMarkers(_results);
    }
  }

  @override
  void didUpdateWidget(covariant ExplorePlaceSearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_searchKey(oldWidget) != _searchKey(widget)) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final key = _searchKey(widget);
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = _dedupePlaceResults(await _search());
      if (!mounted || _searchKey(widget) != key) return;
      setState(() {
        _results = results;
        _loading = false;
      });
      _publishSearchMarkers(results);
    } on Object catch (error) {
      if (!mounted || _searchKey(widget) != key) return;
      setState(() {
        _error = error;
        _results = const [];
        _loading = false;
      });
      _placeOverlayController?.clearSearchResults();
    }
  }

  void _publishSearchMarkers(List<PlaceResult> results) {
    _placeOverlayController?.showSearchResults(
      MapPlaceMarker.searchResultsFromPlaces(results),
    );
  }

  Future<List<PlaceResult>> _search() {
    final hasPoint = widget.latitude != null && widget.longitude != null;
    final radius = widget.radiusMeters ?? 1600;

    if (widget.query.trim().isNotEmpty) {
      return placesClient.searchText(
        query: widget.query,
        maxResultCount: widget.maxResultCount,
        includedType: widget.includedType,
        locationBias: hasPoint
            ? PlaceSearchCircle(
                latitude: widget.latitude!,
                longitude: widget.longitude!,
                radiusMeters: radius,
              )
            : null,
      );
    }

    if (hasPoint) {
      return placesClient.searchNearby(
        latitude: widget.latitude!,
        longitude: widget.longitude!,
        radiusMeters: radius,
        maxResultCount: widget.maxResultCount,
        rankPreference: NearbyRankPreference.distance,
        includedTypes: [
          ?widget.includedType,
        ],
      );
    }

    throw const PlacesException('A place query or location is required');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: bayHopCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.place_rounded,
                size: 18,
                color: BayHopColors.aiBlue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: BayHopText.body(size: 15, weight: FontWeight.w800),
                ),
              ),
              Text(
                'Google',
                style: BayHopText.body(
                  size: 11,
                  weight: FontWeight.w700,
                  color: BayHopColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const _PlacesLoadingRows()
          else if (_error != null)
            ExploreNoteCard(
              text: _error.toString(),
              tone: ExploreNoteTone.warning,
            )
          else if (_results.isEmpty)
            const ExploreNoteCard(text: 'No places found for this search.')
          else
            _PlaceResultsView(
              layout: widget.layout,
              results: _results,
              distanceLabelFor: _distanceLabelFor,
              photoUriFor: _photoUriFor,
              onExplore: (result) => widget.onAction(
                'explore_place',
                result.toJson(),
              ),
              onAdd: (result) => widget.onAction(
                'add_itinerary_stop',
                result.toJson(),
              ),
            ),
          Text(
            'Places data from Google. Results are shown as cards and '
            'eligible map markers.',
            style: BayHopText.body(size: 10.5, color: BayHopColors.faint),
          ),
        ],
      ),
    );
  }

  String? _distanceLabelFor(PlaceResult place) {
    final origin = _origin;
    if (origin == null || place.latitude == null || place.longitude == null) {
      return null;
    }

    final destination = LocationCoordinate(
      latitude: place.latitude!,
      longitude: place.longitude!,
    );
    return '${formatDistanceMeters(origin.distanceTo(destination))} away';
  }

  Uri? _photoUriFor(PlaceResult place) {
    final photo = place.primaryPhoto;
    if (photo == null) return null;

    return placesClient.photoMediaUri(
      photo,
      maxWidthPx: 160,
      maxHeightPx: 160,
    );
  }

  LocationCoordinate? get _origin {
    if (widget.latitude == null || widget.longitude == null) return null;

    return LocationCoordinate(
      latitude: widget.latitude!,
      longitude: widget.longitude!,
    );
  }
}

class _PlaceResultsView extends StatelessWidget {
  const _PlaceResultsView({
    required this.layout,
    required this.results,
    required this.distanceLabelFor,
    required this.photoUriFor,
    required this.onExplore,
    required this.onAdd,
  });

  final ExplorePlaceSearchLayout layout;
  final List<PlaceResult> results;
  final String? Function(PlaceResult result) distanceLabelFor;
  final Uri? Function(PlaceResult result) photoUriFor;
  final ValueChanged<PlaceResult> onExplore;
  final ValueChanged<PlaceResult> onAdd;

  @override
  Widget build(BuildContext context) {
    return switch (layout) {
      ExplorePlaceSearchLayout.carousel => SizedBox(
        height: 224,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: results.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            return SizedBox(
              width: BayHopResponsive.carouselCardWidthFor(context),
              child: _cardFor(results[index], compact: true),
            );
          },
        ),
      ),
      ExplorePlaceSearchLayout.mosaic => LayoutBuilder(
        builder: (context, constraints) {
          return _PlaceResultsMosaic(
            results: results,
            maxWidth: constraints.maxWidth,
            distanceLabelFor: distanceLabelFor,
            photoUriFor: photoUriFor,
            onExplore: onExplore,
            onAdd: onAdd,
          );
        },
      ),
      ExplorePlaceSearchLayout.list => Column(
        children: [
          for (final result in results)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _cardFor(result),
            ),
        ],
      ),
    };
  }

  Widget _cardFor(PlaceResult result, {bool compact = false}) {
    return _PlaceResultCard(
      place: result,
      compact: compact,
      distanceLabel: distanceLabelFor(result),
      photoUri: photoUriFor(result),
      onExplore: () => onExplore(result),
      onAdd: () => onAdd(result),
    );
  }
}

class _PlaceResultsMosaic extends StatelessWidget {
  const _PlaceResultsMosaic({
    required this.results,
    required this.maxWidth,
    required this.distanceLabelFor,
    required this.photoUriFor,
    required this.onExplore,
    required this.onAdd,
  });

  final List<PlaceResult> results;
  final double maxWidth;
  final String? Function(PlaceResult result) distanceLabelFor;
  final Uri? Function(PlaceResult result) photoUriFor;
  final ValueChanged<PlaceResult> onExplore;
  final ValueChanged<PlaceResult> onAdd;

  @override
  Widget build(BuildContext context) {
    final width = maxWidth.isFinite ? maxWidth : 320.0;
    if (width < 380) return _stackedLayout();

    final groups = <List<PlaceResult>>[];
    for (var start = 0; start < results.length; start += 5) {
      final end = start + 5 > results.length ? results.length : start + 5;
      groups.add(results.sublist(start, end));
    }

    return Column(
      children: [
        for (var index = 0; index < groups.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == groups.length - 1 ? 0 : 8,
            ),
            child: _PlaceResultsBentoGroup(
              results: groups[index],
              distanceLabelFor: distanceLabelFor,
              photoUriFor: photoUriFor,
              onExplore: onExplore,
              onAdd: onAdd,
            ),
          ),
      ],
    );
  }

  Widget _stackedLayout() {
    return Column(
      children: [
        for (var index = 0; index < results.length; index++)
          Padding(
            padding: EdgeInsets.only(
              bottom: index == results.length - 1 ? 0 : 8,
            ),
            child: _PlaceResultMosaicCard(
              place: results[index],
              distanceLabel: distanceLabelFor(results[index]),
              photoUri: photoUriFor(results[index]),
              aspectRatio: index == 0 ? 1.35 : 1.55,
              density: index == 0
                  ? _MosaicTileDensity.featured
                  : _MosaicTileDensity.regular,
              onExplore: () => onExplore(results[index]),
              onAdd: () => onAdd(results[index]),
            ),
          ),
      ],
    );
  }
}

class _PlaceResultsBentoGroup extends StatelessWidget {
  const _PlaceResultsBentoGroup({
    required this.results,
    required this.distanceLabelFor,
    required this.photoUriFor,
    required this.onExplore,
    required this.onAdd,
  });

  final List<PlaceResult> results;
  final String? Function(PlaceResult result) distanceLabelFor;
  final Uri? Function(PlaceResult result) photoUriFor;
  final ValueChanged<PlaceResult> onExplore;
  final ValueChanged<PlaceResult> onAdd;

  @override
  Widget build(BuildContext context) {
    final slots = _bentoSlotsFor(results.length);
    return AspectRatio(
      aspectRatio: _placeMosaicAspectRatio(results.length),
      child: _BentoStack(
        children: [
          for (var index = 0; index < results.length; index++)
            _BentoStackItem(
              slot: slots[index],
              child: _PlaceResultMosaicCard(
                place: results[index],
                distanceLabel: distanceLabelFor(results[index]),
                photoUri: photoUriFor(results[index]),
                density: _mosaicTileDensity(index, results.length),
                onExplore: () => onExplore(results[index]),
                onAdd: () => onAdd(results[index]),
              ),
            ),
        ],
      ),
    );
  }
}

class _PlaceResultMosaicCard extends StatelessWidget {
  const _PlaceResultMosaicCard({
    required this.place,
    required this.onExplore,
    required this.onAdd,
    this.distanceLabel,
    this.photoUri,
    this.aspectRatio,
    this.density = _MosaicTileDensity.regular,
  });

  final PlaceResult place;
  final VoidCallback onExplore;
  final VoidCallback onAdd;
  final String? distanceLabel;
  final Uri? photoUri;
  final double? aspectRatio;
  final _MosaicTileDensity density;

  @override
  Widget build(BuildContext context) {
    final card = place.toCardData();
    final labels = [
      ?distanceLabel,
      ...card.metadata,
      ...card.tags,
    ];
    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onExplore,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompact =
                  density == _MosaicTileDensity.compact ||
                  constraints.maxWidth < 158 ||
                  constraints.maxHeight < 140;
              final visibleLabels = labels.take(switch (density) {
                _MosaicTileDensity.featured => 3,
                _MosaicTileDensity.regular => 2,
                _MosaicTileDensity.compact => 1,
              }).toList();
              final showLabels =
                  visibleLabels.isNotEmpty &&
                  constraints.maxWidth >= 130 &&
                  constraints.maxHeight >= (isCompact ? 132 : 158);
              final showSubtitle =
                  !isCompact &&
                  card.subtitle != null &&
                  constraints.maxHeight >= 170;
              final titleSize = switch (density) {
                _MosaicTileDensity.featured => 16.5,
                _MosaicTileDensity.regular => 14.0,
                _MosaicTileDensity.compact => 12.5,
              };
              final titleLines =
                  density == _MosaicTileDensity.featured &&
                      constraints.maxHeight >= 190
                  ? 2
                  : 1;
              final inset = isCompact ? 8.0 : 10.0;
              final chipMaxWidth = constraints.maxWidth - inset * 2;

              return Stack(
                fit: StackFit.expand,
                children: [
                  ExploreNetworkImage(
                    imageUrl: photoUri?.toString(),
                    fallbackImageUrl: null,
                    semanticLabel: card.title,
                    fallbackIcon: Icons.place_rounded,
                    logicalWidth: constraints.maxWidth,
                    logicalHeight: constraints.maxHeight,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.08),
                          Colors.black.withValues(alpha: 0.18),
                          Colors.black.withValues(alpha: 0.76),
                        ],
                      ),
                    ),
                  ),
                  if (photoUri != null &&
                      card.photoAttributionLabel != null &&
                      constraints.maxWidth >= 170 &&
                      constraints.maxHeight >= 150)
                    Positioned(
                      top: 8,
                      left: 8,
                      right: 50,
                      child: _PhotoAttributionPill(
                        label: card.photoAttributionLabel!,
                      ),
                    ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: _ItineraryAddButton(
                      actionContext: place.toJson(),
                      onAdd: onAdd,
                      tooltip: 'Add to itinerary',
                      overlayStyle: true,
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: EdgeInsets.all(inset),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            card.title,
                            maxLines: titleLines,
                            overflow: TextOverflow.ellipsis,
                            style: BayHopText.body(
                              size: titleSize,
                              color: Colors.white,
                              weight: FontWeight.w900,
                              height: 1.08,
                            ),
                          ),
                          if (showSubtitle) ...[
                            const SizedBox(height: 3),
                            Text(
                              card.subtitle!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: BayHopText.body(
                                size: 11.5,
                                color: Colors.white.withValues(alpha: 0.84),
                                height: 1.16,
                              ),
                            ),
                          ],
                          if (showLabels) ...[
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              children: [
                                for (final label in visibleLabels)
                                  _OverlayMetadataChip(
                                    label: label,
                                    maxWidth: chipMaxWidth,
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    if (aspectRatio == null) return tile;
    return AspectRatio(aspectRatio: aspectRatio!, child: tile);
  }
}

class _OverlayMetadataChip extends StatelessWidget {
  const _OverlayMetadataChip({
    required this.label,
    required this.maxWidth,
  });

  final String label;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.22),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: BayHopText.body(
            size: 10.5,
            color: Colors.white,
            weight: FontWeight.w800,
            height: 1,
          ),
        ),
      ),
    );
  }
}

class _PhotoAttributionPill extends StatelessWidget {
  const _PhotoAttributionPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        'Photo: $label',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: BayHopText.body(
          size: 8.5,
          color: Colors.white,
          weight: FontWeight.w700,
          height: 1,
        ),
      ),
    );
  }
}

class _PlaceResultCard extends StatelessWidget {
  const _PlaceResultCard({
    required this.place,
    required this.onExplore,
    required this.onAdd,
    this.distanceLabel,
    this.photoUri,
    this.compact = false,
  });

  final PlaceResult place;
  final VoidCallback onExplore;
  final VoidCallback onAdd;
  final String? distanceLabel;
  final Uri? photoUri;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final card = place.toCardData();
    final allLabels = [
      ?distanceLabel,
      ...card.metadata,
      ...card.tags,
    ];
    final labels = compact ? allLabels.take(4).toList() : allLabels;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF76808A).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BayHopColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _PlacePhotoThumbnail(
                uri: photoUri,
                attributionLabel: card.photoAttributionLabel,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onExplore,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          card.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: BayHopText.body(weight: FontWeight.w800),
                        ),
                        if (card.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            card.subtitle!,
                            maxLines: compact ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: BayHopText.body(
                              size: 12,
                              color: BayHopColors.muted,
                              height: 1.25,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              _ItineraryAddButton(
                actionContext: place.toJson(),
                onAdd: onAdd,
                tooltip: 'Add to itinerary',
              ),
            ],
          ),
          if (labels.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final label in labels) BayHopChip(label: label),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PlacePhotoThumbnail extends StatelessWidget {
  const _PlacePhotoThumbnail({
    required this.uri,
    required this.attributionLabel,
  });

  final Uri? uri;
  final String? attributionLabel;

  @override
  Widget build(BuildContext context) {
    final photoUri = uri;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 82,
        height: 82,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photoUri == null)
              const _ExploreVisualFallback(icon: Icons.place_rounded)
            else
              Image.network(
                photoUri.toString(),
                fit: BoxFit.cover,
                cacheWidth: (82 * MediaQuery.devicePixelRatioOf(context))
                    .round(),
                errorBuilder: (_, _, _) {
                  return const _ExploreVisualFallback(
                    icon: Icons.place_rounded,
                  );
                },
              ),
            if (photoUri != null && attributionLabel != null)
              Align(
                alignment: Alignment.bottomLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.56),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Text(
                      'Photo: $attributionLabel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: BayHopText.body(
                        size: 8.5,
                        color: Colors.white,
                        weight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

enum ExploreNoteTone { neutral, warning }

class ExploreNoteCard extends StatelessWidget {
  const ExploreNoteCard({
    required this.text,
    this.tone = ExploreNoteTone.neutral,
    super.key,
  });

  factory ExploreNoteCard.fromJson(JsonMap json) {
    return ExploreNoteCard(
      text: json_value.trimmedString(json['text']),
      tone: json_value.trimmedString(json['tone']) == 'warning'
          ? ExploreNoteTone.warning
          : ExploreNoteTone.neutral,
    );
  }

  final String text;
  final ExploreNoteTone tone;

  @override
  Widget build(BuildContext context) {
    final warning = tone == ExploreNoteTone.warning;
    final color = warning ? BayHopColors.warn : BayHopColors.aiBlue;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            warning ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
            color: color,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: BayHopText.body(
                size: 12.5,
                color: warning ? BayHopColors.warnText : BayHopColors.ink2,
                height: 1.35,
                weight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlacesLoadingRows extends StatelessWidget {
  const _PlacesLoadingRows();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        BayHopSkeletonBar(width: double.infinity, height: 54, radius: 12),
        SizedBox(height: 8),
        BayHopSkeletonBar(width: double.infinity, height: 54, radius: 12),
      ],
    );
  }
}

String _searchKey(ExplorePlaceSearch widget) {
  return [
    widget.title,
    widget.query,
    widget.layout.name,
    widget.includedType,
    widget.latitude,
    widget.longitude,
    widget.radiusMeters,
    widget.maxResultCount,
  ].join('|');
}

List<PlaceResult> _dedupePlaceResults(Iterable<PlaceResult> results) {
  return _dedupeByKeys(results, _placeResultKeys);
}

List<T> _dedupeByKeys<T>(
  Iterable<T> items,
  Iterable<String> Function(T item) keysFor,
) {
  final seen = <String>{};
  final unique = <T>[];

  for (final item in items) {
    final keys = keysFor(item).toList(growable: false);
    if (keys.isNotEmpty && keys.any(seen.contains)) continue;

    unique.add(item);
    seen.addAll(keys);
  }

  return unique;
}

Iterable<String> _placeResultKeys(PlaceResult place) sync* {
  final id = _normalizeDedupeText(place.id);
  if (id != null) yield 'place:$id';

  yield* _titleAddressKeys(
    title: place.displayName,
    address: place.formattedAddress,
    prefix: 'place-text',
  );
}

Iterable<String> _titleAddressKeys({
  required String? title,
  required String? address,
  required String prefix,
}) sync* {
  final normalizedTitle = _normalizeDedupeText(title);
  if (normalizedTitle == null) return;

  final normalizedAddress = _normalizeDedupeText(address);
  if (normalizedAddress == null) {
    yield '$prefix:$normalizedTitle';
    return;
  }

  yield '$prefix:$normalizedTitle|$normalizedAddress';
}

String? _normalizeDedupeText(String? value) {
  final normalized = value?.trim().toLowerCase().replaceAll(
    RegExp(r'\s+'),
    ' ',
  );
  if (normalized == null || normalized.isEmpty) return null;
  return normalized;
}

String? _fallbackImageUrlFor(Iterable<String?> cues) {
  return fallbackExploreImageUrlFor(cues);
}

String? _usableImageUrl(String? value) {
  final text = _nullableString(value);
  if (!isUsableExploreImageUrl(text)) return null;
  return text;
}

String? _nullableString(Object? value) {
  final text = json_value.trimmedString(value);
  return text.isEmpty ? null : text;
}

double? _nullableDouble(Object? value) {
  if (value is double) return value;
  if (value is int) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

ExplorePlaceSearchLayout _placeSearchLayout(Object? value) {
  return switch (_nullableString(value)) {
    'carousel' => ExplorePlaceSearchLayout.carousel,
    'mosaic' => ExplorePlaceSearchLayout.mosaic,
    _ => ExplorePlaceSearchLayout.list,
  };
}

/// Wraps a horizontally-scrolling chip strip [child] with soft edge fades on
/// phone-width screens, hinting that the row scrolls instead of looking like a
/// crowded, clipped single row. The fades are [IgnorePointer]s, so they never
/// intercept a chip tap or block an edge drag; they also disappear entirely on
/// wider (tablet/desktop) layouts where the chips already fit.
class BayHopEdgeFadeChipStrip extends StatelessWidget {
  const BayHopEdgeFadeChipStrip({
    required this.child,
    this.fadeColor = BayHopColors.bgTop,
    this.fadeWidth = 22,
    super.key,
  });

  final Widget child;
  final Color fadeColor;
  final double fadeWidth;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.sizeOf(context).width > BayHopResponsive.phoneMax) {
      return child;
    }

    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _EdgeFade(
                  width: fadeWidth,
                  color: fadeColor,
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                const Spacer(),
                _EdgeFade(
                  width: fadeWidth,
                  color: fadeColor,
                  begin: Alignment.centerRight,
                  end: Alignment.centerLeft,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _EdgeFade extends StatelessWidget {
  const _EdgeFade({
    required this.width,
    required this.color,
    required this.begin,
    required this.end,
  });

  final double width;
  final Color color;
  final Alignment begin;
  final Alignment end;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: begin,
            end: end,
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

/// The add-to-itinerary affordance on generated cards.
///
/// When an [ItineraryScope] is present and the place is already saved, the
/// button flips to a filled purple check and disables, so the saved state is
/// visible right where the user acted. Without a scope (cards pumped
/// standalone in widget tests) it always renders the plain add button. Only
/// implicit, finite animation is used — catalog cards must stay free of
/// AnimationControllers so widget tests can render them without pending
/// timers.
class _ItineraryAddButton extends StatelessWidget {
  const _ItineraryAddButton({
    required this.actionContext,
    required this.onAdd,
    required this.tooltip,
    this.overlayStyle = false,
  });

  final Map<String, Object?> actionContext;
  final VoidCallback onAdd;
  final String tooltip;

  /// Compact translucent-white styling for buttons floating over photos.
  final bool overlayStyle;

  @override
  Widget build(BuildContext context) {
    final itinerary = ItineraryScope.maybeOf(context);
    final isAdded = itinerary?.containsActionContext(actionContext) ?? false;

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) {
        return ScaleTransition(scale: animation, child: child);
      },
      child: isAdded
          ? _AddedCheckBadge(
              key: const ValueKey('added'),
              overlayStyle: overlayStyle,
            )
          : overlayStyle
          ? IconButton.filledTonal(
              key: const ValueKey('not-added'),
              tooltip: tooltip,
              onPressed: onAdd,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white.withValues(alpha: 0.88),
                foregroundColor: BayHopColors.ink,
                fixedSize: const Size(38, 38),
                minimumSize: const Size(38, 38),
                padding: EdgeInsets.zero,
              ),
              icon: const Icon(Icons.add_rounded, size: 21),
            )
          : IconButton.filledTonal(
              key: const ValueKey('not-added'),
              tooltip: tooltip,
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
            ),
    );
  }
}

class _AddedCheckBadge extends StatelessWidget {
  const _AddedCheckBadge({required this.overlayStyle, super.key});

  final bool overlayStyle;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: overlayStyle ? 38.0 : 40.0,
      height: overlayStyle ? 38.0 : 40.0,
      decoration: const BoxDecoration(
        color: BayHopColors.aiPurple,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x2E5A4BE0),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: const Icon(
        Icons.check_rounded,
        size: 21,
        color: Colors.white,
      ),
    );

    return Tooltip(
      message: 'In itinerary',
      child: overlayStyle
          ? badge
          : SizedBox.square(dimension: 48, child: Center(child: badge)),
    );
  }
}
