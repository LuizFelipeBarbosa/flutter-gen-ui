import 'dart:async';

import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_focus_controller.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:json_schema_builder/json_schema_builder.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

const String mapSpotlightPromptRules = '''
MapSpotlight rules:
- Use MapSpotlight when recommending 2+ specific places worth seeing spatially (stops, venues, landmarks). Use at most one MapSpotlight per response.
- Never invent coordinates; every placeQuery must include both the place name and its city so Google Places resolves it.
- Set confidence to "estimated" when unsure, or "grounded"/omit when confident.''';

final CatalogItem mapSpotlightCatalogItem = CatalogItem(
  name: 'MapSpotlight',
  dataSchema: S.object(
    description:
        'Interactive curated map legend resolved through Google Places.',
    properties: {
      'title': S.string(description: 'Card heading.'),
      'focusZoom': S.number(description: 'Optional camera zoom.'),
      'pins': S.list(
        minItems: 1,
        maxItems: 8,
        items: S.object(
          properties: {
            'label': S.string(),
            'placeQuery': S.string(description: 'Place name + city.'),
            'subtitle': S.string(),
            'confidence': S.string(enumValues: const ['grounded', 'estimated']),
          },
          required: const ['label', 'placeQuery'],
        ),
      ),
    },
    required: const ['title', 'pins'],
  ),
  widgetBuilder: MapSpotlight.fromContext,
  exampleData: [
    () => '''
[{"id":"root","component":"MapSpotlight","title":"Waterfront stops worth a look","pins":[{"label":"Ferry Building","placeQuery":"Ferry Building, San Francisco","subtitle":"Food hall and ferry views by Embarcadero BART.","confidence":"grounded"},{"label":"Exploratorium","placeQuery":"Exploratorium, San Francisco"},{"label":"Musée Mécanique","placeQuery":"Musée Mécanique, San Francisco","confidence":"estimated"}]}]''',
  ],
);

@immutable
class MapSpotlightPin {
  const MapSpotlightPin({
    required this.label,
    required this.placeQuery,
    this.subtitle,
    this.confidence,
  });
  factory MapSpotlightPin.fromJson(JsonObject j) => .new(
    label: trimmedString(j['label'], 'Place'),
    placeQuery: trimmedString(j['placeQuery']),
    subtitle: nullableTrimmedString(j['subtitle']),
    confidence: nullableTrimmedString(j['confidence']),
  );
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
    this.onAction,
    super.key,
  });
  factory MapSpotlight.fromContext(CatalogItemContext ctx) {
    final j = map(ctx.data);
    return .new(
      title: trimmedString(j['title'], 'Map highlights'),
      pins: [for (final p in strictMapList(j['pins'])) .fromJson(p)],
      focusZoom: nullableDouble(j['focusZoom']),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String title;
  final List<MapSpotlightPin> pins;
  final double? focusZoom;
  final GooglePlacesClient? client;
  final void Function(String actionName, JsonMap context)? onAction;
  @override
  State<MapSpotlight> createState() => _MapSpotlightState();
}

class _MapSpotlightState extends State<MapSpotlight>
    with PlacesClientResolver<MapSpotlight> {
  Map<int, LocationCoordinate> _coords = const {};
  int? _selectedIndex;
  bool _loading = true;
  int _resolveToken = 0;
  @override
  GooglePlacesClient? get widgetPlacesClient => widget.client;
  @override
  void onPlacesClientReady() => unawaited(_resolvePins());
  @override
  void didUpdateWidget(covariant MapSpotlight old) {
    super.didUpdateWidget(old);
    if (_sig(old.pins) != _sig(widget.pins) || old.client != widget.client) {
      _loading = true;
      _coords = const {};
      _selectedIndex = null;
      unawaited(_resolvePins());
    }
  }

  String _sig(List<MapSpotlightPin> pins) =>
      pins.map((p) => '${p.label}|${p.placeQuery}|${p.subtitle}').join(';');
  Future<void> _resolvePins() async {
    final token = ++_resolveToken;
    final pins = widget.pins;
    var resolved = List<PlaceResult?>.filled(pins.length, null);
    try {
      final qs = {
        for (final p in pins)
          if (p.placeQuery.isNotEmpty) p.placeQuery,
      }.toList();
      final hits = await Future.wait([
        for (final q in qs)
          placesClient
              .searchText(query: q, maxResultCount: 1)
              .then((r) => r.firstOrNull, onError: (_) => null),
      ]);
      final byQ = {for (var i = 0; i < qs.length; i++) qs[i]: hits[i]};
      resolved = [
        for (final p in pins) p.placeQuery.isEmpty ? null : byQ[p.placeQuery],
      ];
    } on Object catch (e) {
      debugPrint('MapSpotlight resolution failed: $e');
    }
    if (!mounted || token != _resolveToken) return;
    final markers = <MapPlaceMarker>[];
    final coords = <int, LocationCoordinate>{};
    var lat = 0.0;
    var lng = 0.0;
    for (final (i, place) in resolved.indexed) {
      if (place case PlaceResult(:final latitude?, :final longitude?)) {
        final c = LocationCoordinate(latitude: latitude, longitude: longitude);
        if (!c.isValid) continue;
        lat += latitude;
        lng += longitude;
        coords[i] = c;
        markers.add(
          .new(
            id: 'map-spotlight-$i-${place.id}',
            label: pins[i].label,
            subtitle: pins[i].subtitle,
            coordinate: c,
            kind: .modelAnnotation,
            googleMapsUri: place.googleMapsUri,
          ),
        );
      }
    }
    setState(() {
      _coords = .unmodifiable(coords);
      _loading = false;
    });
    if (markers.isEmpty) return;
    try {
      final n = markers.length;
      MapPlaceOverlayScope.maybeOf(context)?.showModelAnnotations(markers);
      MapFocusScope.maybeOf(context)?.focus(
        .new(latitude: lat / n, longitude: lng / n),
        zoom: widget.focusZoom ?? (n == 1 ? 15 : 13),
      );
    } on Object catch (e) {
      debugPrint('MapSpotlight map update failed: $e');
    }
  }

  void _focusPin(int i) {
    final coord = _coords[i];
    if (coord == null) return;
    setState(() => _selectedIndex = i);
    MapFocusScope.maybeOf(context)?.focus(coord, zoom: 15.5);
  }

  @override
  Widget build(BuildContext context) => bayHopCard(
    padding: const .all(15),
    child: _col([
      _row([
        _ic(PhosphorIconsRegular.mapPinArea, 18, BayHopColors.accent),
        Expanded(child: Text(widget.title, style: BayHopText.bold15)),
      ], 8),
      if (_loading)
        _row([
          _ic(PhosphorIconsRegular.crosshair, 16, BayHopColors.muted),
          Text('Locating stops on the map…', style: BayHopText.muted),
        ], 8)
      else
        Column(
          crossAxisAlignment: .stretch,
          children: [
            for (final (i, pin) in widget.pins.indexed) ...[
              if (i > 0)
                const Divider(
                  height: 12,
                  thickness: 1,
                  color: BayHopColors.hairline,
                ),
              _pin(pin, i, _coords.containsKey(i)),
            ],
          ],
        ),
    ], 10),
  );

  Widget _pin(MapSpotlightPin pin, int i, bool ok) {
    final selected = _selectedIndex == i;
    final inner = _row(
      [
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: selected
                ? BayHopColors.accent
                : (ok ? BayHopColors.ink : BayHopColors.chipBg),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Center(
            child: Text(
              '${i + 1}',
              style: BayHopText.mono(
                size: 11.5,
                weight: .w700,
                color: ok ? Colors.white : BayHopColors.muted,
              ),
            ),
          ),
        ),
        Expanded(
          child: _col([
            Text(pin.label, style: BayHopText.bold),
            if (pin.subtitle case final sub?)
              Text(sub, style: BayHopText.muted),
            if (!ok) Text('Not found on map', style: BayHopText.faint),
            if (pin.confidence == 'estimated')
              const BayHopConfidenceBadge(confidence: .estimated, pill: true),
          ], 3),
        ),
        if (ok)
          _ic(
            PhosphorIconsRegular.crosshair,
            16,
            selected ? BayHopColors.accent : BayHopColors.faint,
          ),
      ],
      10,
      .start,
    );
    final decorated = Container(
      padding: const .symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: selected ? BayHopColors.accentSoft : Colors.transparent,
        borderRadius: .circular(10),
        border: selected
            ? Border.all(color: BayHopColors.accent.withValues(alpha: 0.35))
            : null,
      ),
      child: inner,
    );
    return KeyedSubtree(
      key: ValueKey('map-spotlight-pin-$i'),
      child: Opacity(
        opacity: ok ? 1 : 0.55,
        child: ok ? exTap(decorated, () => _focusPin(i), 10) : decorated,
      ),
    );
  }
}

Widget _col(List<Widget> c, double s) =>
    Column(crossAxisAlignment: .start, spacing: s, children: c);
Widget _row(List<Widget> c, double s, [CrossAxisAlignment a = .center]) =>
    Row(crossAxisAlignment: a, spacing: s, children: c);
Icon _ic(IconData d, double s, Color c) => Icon(d, size: s, color: c);
