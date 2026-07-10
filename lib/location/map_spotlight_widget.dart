import 'dart:async';

import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

@immutable
class MapSpotlightPin {
  const MapSpotlightPin({
    required this.label,
    required this.placeQuery,
    this.subtitle,
    this.confidence,
  });

  factory MapSpotlightPin.fromJson(json_value.JsonObject json) {
    return MapSpotlightPin(
      label: json_value.trimmedString(json['label'], 'Place'),
      placeQuery: json_value.trimmedString(json['placeQuery']),
      subtitle: json_value.nullableTrimmedString(json['subtitle']),
      confidence: json_value.nullableTrimmedString(json['confidence']),
    );
  }

  final String label;
  final String placeQuery;
  final String? subtitle;
  final String? confidence;
}

class MapSpotlight extends StatefulWidget {
  const MapSpotlight({
    required this.title,
    required this.pins,
    this.focusZoom,
    this.client,
    super.key,
  });

  factory MapSpotlight.fromContext(CatalogItemContext context) {
    final json = context.data as JsonMap;
    return MapSpotlight(
      title: json_value.trimmedString(json['title'], 'Map highlights'),
      pins: [
        for (final pin in json_value.strictMapList(json['pins']))
          MapSpotlightPin.fromJson(pin),
      ],
      focusZoom: json_value.nullableDouble(json['focusZoom']),
    );
  }

  final String title;
  final List<MapSpotlightPin> pins;
  final double? focusZoom;
  final GooglePlacesClient? client;

  @override
  State<MapSpotlight> createState() => _MapSpotlightState();
}

class _MapSpotlightState extends State<MapSpotlight>
    with PlacesClientResolver<MapSpotlight> {
  Set<int> _resolvedMarkerIndexes = const {};
  bool _hasResolved = false;
  bool _loading = true;

  @override
  GooglePlacesClient? get widgetPlacesClient => widget.client;

  @override
  void onPlacesClientReady() {
    if (_hasResolved) return;
    _hasResolved = true;
    unawaited(_resolvePins());
  }

  Future<void> _resolvePins() async {
    var resolvedPlaces = const <PlaceResult?>[];
    try {
      final queries = widget.pins.map((pin) => pin.placeQuery).toSet();
      final resolvedEntries = await Future.wait([
        for (final query in queries)
          _resolveQuery(query).then((place) => MapEntry(query, place)),
      ]);
      final placesByQuery = Map<String, PlaceResult?>.fromEntries(
        resolvedEntries,
      );
      resolvedPlaces = [
        for (final pin in widget.pins) placesByQuery[pin.placeQuery],
      ];
    } on Object catch (error, stackTrace) {
      debugPrint('MapSpotlight resolution failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      resolvedPlaces = List.filled(widget.pins.length, null);
    }

    if (!mounted) return;

    final markers = <MapPlaceMarker>[];
    final resolvedMarkerIndexes = <int>{};
    for (var index = 0; index < resolvedPlaces.length; index++) {
      final place = resolvedPlaces[index];
      final latitude = place?.latitude;
      final longitude = place?.longitude;
      if (!_isValidCoordinate(latitude, longitude)) continue;

      final pin = widget.pins[index];
      markers.add(
        MapPlaceMarker(
          id: 'map-spotlight-$index-${place!.id}',
          label: pin.label,
          subtitle: pin.subtitle,
          coordinate: LocationCoordinate(
            latitude: latitude!,
            longitude: longitude!,
          ),
          kind: MapPlaceMarkerKind.modelAnnotation,
          googleMapsUri: place.googleMapsUri,
        ),
      );
      resolvedMarkerIndexes.add(index);
    }

    setState(() {
      _resolvedMarkerIndexes = Set.unmodifiable(resolvedMarkerIndexes);
      _loading = false;
    });

    try {
      if (markers.isNotEmpty) {
        MapPlaceOverlayScope.maybeOf(context)?.showModelAnnotations(markers);

        final latitude =
            markers.fold<double>(
              0,
              (sum, marker) => sum + marker.coordinate.latitude,
            ) /
            markers.length;
        final longitude =
            markers.fold<double>(
              0,
              (sum, marker) => sum + marker.coordinate.longitude,
            ) /
            markers.length;
        MapFocusScope.maybeOf(context)?.focus(
          LocationCoordinate(latitude: latitude, longitude: longitude),
          zoom: widget.focusZoom ?? (markers.length == 1 ? 15 : 13),
        );
      }
    } on Object catch (error, stackTrace) {
      debugPrint('MapSpotlight map update failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<PlaceResult?> _resolveQuery(String query) async {
    try {
      final results = await placesClient.searchText(
        query: query,
        maxResultCount: 1,
      );
      return results.isEmpty ? null : results.first;
    } on Object catch (error) {
      debugPrint('MapSpotlight could not resolve "$query": $error');
      return null;
    }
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
                Icons.assistant_navigation,
                size: 19,
                color: BayHopColors.aiPurple,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.title,
                  style: BayHopText.body(size: 15, weight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_loading)
            Row(
              children: [
                const Icon(
                  Icons.location_searching,
                  size: 17,
                  color: BayHopColors.muted,
                ),
                const SizedBox(width: 8),
                Text(
                  'Finding places on the map…',
                  style: BayHopText.body(size: 12, color: BayHopColors.muted),
                ),
              ],
            )
          else
            for (var index = 0; index < widget.pins.length; index++) ...[
              if (index > 0) const SizedBox(height: 10),
              _MapSpotlightPinRow(
                key: ValueKey('map-spotlight-pin-$index'),
                pin: widget.pins[index],
                resolved: _resolvedMarkerIndexes.contains(index),
              ),
            ],
        ],
      ),
    );
  }
}

class _MapSpotlightPinRow extends StatelessWidget {
  const _MapSpotlightPinRow({
    required this.pin,
    required this.resolved,
    super.key,
  });

  final MapSpotlightPin pin;
  final bool resolved;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: resolved ? 1 : 0.5,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: BayHopColors.aiPurple.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.place_rounded,
              size: 17,
              color: BayHopColors.aiPurple,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pin.label,
                  style: BayHopText.body(size: 13, weight: FontWeight.w700),
                ),
                if (pin.subtitle case final subtitle?) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: BayHopText.body(
                      size: 12,
                      color: BayHopColors.muted,
                    ),
                  ),
                ],
                if (!resolved) ...[
                  const SizedBox(height: 3),
                  Text(
                    'not found on map',
                    style: BayHopText.body(
                      size: 11,
                      weight: FontWeight.w600,
                      color: BayHopColors.muted,
                    ),
                  ),
                ],
                if (pin.confidence == 'estimated') ...[
                  const SizedBox(height: 5),
                  const BayHopConfidenceBadge(
                    confidence: BayHopConfidence.estimated,
                    pill: true,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

bool _isValidCoordinate(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return false;
  return latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}
