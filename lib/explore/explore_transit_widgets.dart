import 'dart:async';

import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
typedef _Route = (PlaceResult?, String?, String?, String?, bool);
const _Route _emptyRoute = (null, null, null, null, false);

class TransitRoutePreview extends StatefulWidget {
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
    this.confidence = .estimated,
    this.placesClient,
    this.routeClient,
    this.originProvider,
    this.now,
    super.key,
  });
  factory TransitRoutePreview.fromContext(
    CatalogItemContext ctx, {
    LocationCoordinate? Function()? originProvider,
  }) {
    final m = j.map(ctx.data);
    return TransitRoutePreview(
      originProvider: originProvider,
      originLabel: j.string(m['originLabel'], 'Origin'),
      destinationLabel: j.string(m['destinationLabel'], 'Destination'),
      destinationQuery: j.nullableString(m['destinationQuery']),
      modes: j.stringList(m['modes']).take(4).toList(),
      transfers: j.string(m['transfers'], 'unknown'),
      travelTimeLabel: j.string(m['travelTimeLabel'], 'unknown'),
      walkingTimeLabel: j.string(m['walkingTimeLabel'], 'unknown'),
      fareLabel: j.string(m['fareLabel'], 'unknown'),
      serviceAlerts: j.string(m['serviceAlerts'], 'unknown'),
      accessibilityNote: j.nullableString(m['accessibilityNote']),
      fallbackNote: j.nullableString(m['fallbackNote']),
      confidence: bayHopConfidenceFromJson(m['confidence']),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String originLabel;
  final String destinationLabel;
  final String? destinationQuery;
  final List<String> modes;
  final String transfers;
  final String travelTimeLabel;
  final String walkingTimeLabel;
  final String fareLabel;
  final String serviceAlerts;
  final String? accessibilityNote;
  final String? fallbackNote;
  final BayHopConfidence confidence;
  final GooglePlacesClient? placesClient;
  final TransitRouteClient? routeClient;
  final LocationCoordinate? Function()? originProvider;
  final DateTime Function()? now;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  State<TransitRoutePreview> createState() => _TransitRoutePreviewState();
}

class _TransitRoutePreviewState extends State<TransitRoutePreview>
    with PlacesClientResolver<TransitRoutePreview> {
  TransitRouteClient? _ownedRouteClient;
  _Route _s = _emptyRoute;
  int _groundToken = 0;
  TransitRouteClient get _rc =>
      widget.routeClient ?? (_ownedRouteClient ??= GoogleRoutesTransitClient());
  @override
  GooglePlacesClient? get widgetPlacesClient => widget.placesClient;
  @override
  void onPlacesClientReady() => unawaited(_groundRoute());
  @override
  void didUpdateWidget(covariant TransitRoutePreview old) {
    super.didUpdateWidget(old);
    String k(TransitRoutePreview x) =>
        '${x.destinationQuery}|${x.originLabel}|${x.destinationLabel}';
    if (k(old) != k(widget)) {
      _s = _emptyRoute;
      unawaited(_groundRoute());
    }
  }

  @override
  void dispose() {
    _ownedRouteClient?.close();
    super.dispose();
  }

  Future<void> _groundRoute() async {
    final (tok, w) = (++_groundToken, widget);
    final p = (await exEnrichOne(placesClient, w.destinationQuery))?.place;
    if (!mounted || tok != _groundToken) return;
    if (p != null) setState(() => _s = (p, _s.$2, _s.$3, _s.$4, _s.$5));
    final (o, la, ln) = (w.originProvider?.call(), p?.latitude, p?.longitude);
    if (o == null || la == null || ln == null) return;
    try {
      final r = await _rc.fetchBestRoute(
        origin: o,
        destination: LocationCoordinate(latitude: la, longitude: ln),
        departureTime: (w.now ?? DateTime.now)(),
        originName: w.originLabel,
        destinationName: w.destinationLabel,
      );
      if (!mounted || tok != _groundToken) return;
      final c = r.changes;
      final tr = c == 0 ? 'No transfers' : '$c transfer${c == 1 ? '' : 's'}';
      final fr = r.fare.isNotEmpty ? r.fare : _s.$4;
      setState(() => _s = (_s.$1, '${r.durationMinutes} min', tr, fr, true));
    } on Object {
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final (p, time, tr, fare, g) = _s;
    final ctx = <String, Object?>{
      'originLabel': w.originLabel,
      'destinationLabel': w.destinationLabel,
      'destinationQuery': ?w.destinationQuery,
      if (p != null) 'place': p.toJson(),
      'latitude': ?p?.latitude,
      'longitude': ?p?.longitude,
    };
    final hd = _T.display(size: 15);
    Widget f(IconData i, String l, String v) =>
        ExploreFactRow(icon: i, label: l, value: v);
    final alert = isUnknownFact(w.serviceAlerts)
        ? f(Icons.warning_amber_rounded, 'Service alerts', w.serviceAlerts)
        : ExploreNoteCard(text: w.serviceAlerts, tone: .warning);
    final facts = exCol([
      f(Icons.schedule_rounded, 'Travel time', time ?? w.travelTimeLabel),
      f(Icons.swap_horiz_rounded, 'Transfers', tr ?? w.transfers),
      f(Icons.directions_walk_rounded, 'Walking', w.walkingTimeLabel),
      f(Icons.payments_rounded, 'Fare', fare ?? w.fareLabel),
      alert,
      if (w.accessibilityNote case final a?)
        f(Icons.accessible_rounded, 'Accessibility', a),
    ], 8);
    final arr = Text('→', style: _T.mono(size: 15, color: _C.faint));
    Widget tx(String s) => Flexible(child: exTxt(s, hd));
    final bdg = BayHopConfidenceBadge(confidence: g ? .live : w.confidence);
    Widget mPill(String m) => ExplorePill(
      label: j.capitalize(m),
      icon: _modeIcon(m),
      fontSize: 12,
      padding: exHv(11, 6),
    );
    final modes = [for (final m in w.modes) mPill(m)];
    final fn = w.fallbackNote;
    final fbSt = _T.faint.copyWith(fontStyle: .italic);
    final fb = fn == null ? null : Text('Fallback: $fn', style: fbSt);
    void nav() => w.onAction('start_navigation', ctx);
    final btn = exBtn('Start navigation', Icons.navigation_rounded, nav, 1);
    final rt = exRowC([tx(w.originLabel), arr, tx(w.destinationLabel)], 6);
    final top = exRow([exE(rt), bdg], 8);
    final kids = [top, if (modes.isNotEmpty) exWrap(modes), facts, ?fb, btn];
    return bayHopCard(child: exCol(kids, 11));
  }
}

enum GeneratedItineraryStopKind { stop, food, rest }

class GeneratedItineraryStop {
  const GeneratedItineraryStop({
    required this.title,
    this.placeQuery,
    this.category,
    this.durationMinutes,
    this.transitLegLabel = 'unknown',
    this.kind = .stop,
    this.notes,
  });
  factory GeneratedItineraryStop.fromJson(JsonMap m) {
    final k = j.nullableString(m['kind'])?.toLowerCase();
    return GeneratedItineraryStop(
      title: j.string(m['title'], 'Stop'),
      placeQuery: j.nullableString(m['placeQuery']),
      category: j.nullableString(m['category']),
      durationMinutes: j.nullableInteger(m['durationMinutes']),
      transitLegLabel: j.string(m['transitLegLabel'], 'unknown'),
      kind: k == 'food' ? .food : (k == 'rest' ? .rest : .stop),
      notes: j.nullableString(m['notes']),
    );
  }
  final String title;
  final String? placeQuery;
  final String? category;
  final int? durationMinutes;
  final String transitLegLabel;
  final GeneratedItineraryStopKind kind;
  final String? notes;
  JsonMap toActionContext() => {
    'title': title,
    'category': ?category,
    'durationMinutes': ?durationMinutes,
    'notes': ?notes,
  };
}

class GeneratedItineraryTimeline extends StatefulWidget {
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
  factory GeneratedItineraryTimeline.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final raw = j.mapList(m['stops']).take(6);
    return GeneratedItineraryTimeline(
      title: j.string(m['title'], 'Itinerary'),
      summary: j.nullableString(m['summary']),
      durationLabel: j.nullableString(m['durationLabel']),
      budgetLabel: j.nullableString(m['budgetLabel']),
      transitHint: j.nullableString(m['transitHint']),
      addAllLabel: j.string(m['addAllLabel'], 'Add all stops'),
      stops: [for (final x in raw) GeneratedItineraryStop.fromJson(x)],
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String title;
  final String? summary;
  final String? durationLabel;
  final String? budgetLabel;
  final String? transitHint;
  final String addAllLabel;
  final List<GeneratedItineraryStop> stops;
  final GooglePlacesClient? placesClient;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  State<GeneratedItineraryTimeline> createState() =>
      _GeneratedItineraryTimelineState();
}

class _GeneratedItineraryTimelineState extends State<GeneratedItineraryTimeline>
    with PlacesClientResolver<GeneratedItineraryTimeline> {
  final Map<int, PlaceEnrichment> _enrichments = {};
  int _loadToken = 0;
  @override
  GooglePlacesClient? get widgetPlacesClient => widget.placesClient;
  @override
  void onPlacesClientReady() => unawaited(_loadEnrichments());
  @override
  void didUpdateWidget(covariant GeneratedItineraryTimeline old) {
    super.didUpdateWidget(old);
    if (_key(old.stops) != _key(widget.stops)) {
      _enrichments.clear();
      unawaited(_loadEnrichments());
    }
  }

  String _key(List<GeneratedItineraryStop> s) =>
      [for (final x in s) '${x.title}|${x.placeQuery ?? ''}'].join(';');
  Future<void> _loadEnrichments() {
    final (tok, s) = (++_loadToken, widget.stops);
    return Future.wait([
      for (var i = 0; i < s.length; i++)
        exEnrichOne(placesClient, s[i].placeQuery ?? s[i].title).then((e) {
          if (mounted && tok == _loadToken && e != null) {
            setState(() => _enrichments[i] = e);
          }
        }),
    ]);
  }

  JsonMap _ctx(int i) {
    final (s, p) = (widget.stops[i], _enrichments[i]?.place);
    if (p == null) return s.toActionContext();
    return {
      ...s.toActionContext(),
      ...p.toJson(),
      'title': p.displayName,
      'address': ?p.formattedAddress,
      'category': ?(p.types.isEmpty ? s.category : j.typeLabel(p.types.first)),
    };
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final ms = [?w.durationLabel, ?w.budgetLabel, ?w.transitHint];
    final meta = [for (final v in ms) ExploreFactRow(value: v, chip: true)];
    final n = w.stops.length;
    List<JsonMap> all() => [for (var i = 0; i < n; i++) _ctx(i)];
    void addAll() => w.onAction('add_itinerary_stops', {'stops': all()});
    void nav() =>
        w.onAction('start_navigation', {'title': w.title, 'stops': all()});
    final b1 = exBtn(w.addAllLabel, Icons.playlist_add_check_rounded, addAll);
    final b2 = exBtn('Start navigation', Icons.navigation_rounded, nav, 2);
    final items = [for (var i = 0; i < n; i++) ..._item(i)];
    final sum = w.summary;
    final col = exCol([
      Text(w.title, style: _T.display(size: 18, height: 1.1)),
      if (sum != null && sum.isNotEmpty) Text(sum, style: _T.ink2),
      if (meta.isNotEmpty) exWrap(meta),
      exCol(items),
      exCol([b1, b2], 8),
    ], 10);
    return bayHopCard(child: col);
  }

  List<Widget> _item(int i) {
    final s = widget.stops[i];
    final (c, ic) = switch (s.kind) {
      .food => (_C.warn, Icons.restaurant_rounded),
      .rest => (_C.aiBlue, Icons.local_cafe_rounded),
      .stop => (_C.aiPurple, null),
    };
    const w = Colors.white;
    final nSt = _T.mono(size: 11, weight: .w800, color: w);
    final inn = ic != null ? exIc(ic, 14, w) : Text('${i + 1}', style: nSt);
    final sq = SizedBox.square(dimension: 26, child: Center(child: inn));
    const ti = Icons.tram_rounded;
    final t = s.transitLegLabel;
    final l = ExploreFactRow(icon: ti, label: 'transit', value: t, mono: true);
    final bar = Container(width: 2, color: _C.faintLine);
    final ln = i < widget.stops.length - 1 ? exE(bar) : null;
    final rail = Column(children: [exBox(sq, c, 99), ?ln]);
    final row = exPadE(const .only(bottom: 10), _stopRow(i));
    return [
      if (i > 0) exPadE(const .fromLTRB(38, 4, 0, 4), l),
      IntrinsicHeight(child: exRowS([rail, exE(row)], 12)),
    ];
  }

  Widget _stopRow(int i) {
    final (s, e, ctx) = (widget.stops[i], _enrichments[i], _ctx(i));
    final dm = s.durationMinutes;
    final meta = [?s.category, if (dm != null) '$dm min'];
    final u = e?.photoUri;
    const pi = Icons.place_rounded;
    final th = u == null ? null : exSq(56, exImg('$u', pi, 56, 56), 12);
    final info = exCol([
      Text(e?.place.displayName ?? s.title, style: _T.bold),
      if (meta.isNotEmpty) Text(meta.join(' · '), style: _T.muted),
      if (s.notes != null) Text(s.notes!, style: _T.faint),
    ], 3);
    final b = ItineraryAddButton(
      actionContext: ctx,
      tooltip: 'Add stop',
      onAdd: () => widget.onAction('add_itinerary_stop', ctx),
    );
    return exRow([exE(info), ?th, b], 8);
  }
}

IconData _modeIcon(String m) => switch (m.trim().toLowerCase()) {
  'train' || 'subway' || 'metro' => Icons.tram_rounded,
  'bus' => Icons.directions_bus_rounded,
  'ferry' => Icons.directions_boat_rounded,
  'walk' => Icons.directions_walk_rounded,
  _ => Icons.directions_transit_rounded,
};
