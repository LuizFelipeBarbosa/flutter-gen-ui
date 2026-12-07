import 'dart:async';

import 'package:bayhop/explore/explore_image_resolver.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
typedef _PC = GooglePlacesClient;
const Color _w = Colors.white;
const Color _w22 = Color(0x38FFFFFF);
const Color _cardBg = BayHopColors.surfaceSubtle;
void Function(String, JsonMap) exploreActionDispatcher(CatalogItemContext c) =>
    (n, d) => c.dispatchEvent(
      UserActionEvent(name: n, sourceComponentId: c.id, context: d),
    );
Widget exE(Widget c) => Expanded(child: c);
Widget exCol(List<Widget> c, [double g = 0]) =>
    Column(crossAxisAlignment: .start, spacing: g, children: c);
Widget exColS(List<Widget> c, [double g = 0]) =>
    Column(crossAxisAlignment: .stretch, spacing: g, children: c);
Widget exRow(List<Widget> c, [double g = 0]) =>
    Row(crossAxisAlignment: .start, spacing: g, children: c);
Widget exRowC(List<Widget> c, [double g = 0]) => Row(spacing: g, children: c);
Widget exRowS(List<Widget> c, [double g = 0]) =>
    Row(crossAxisAlignment: .stretch, spacing: g, children: c);
Widget exWrap(List<Widget> c, [double g = 7]) =>
    Wrap(spacing: g, runSpacing: g, children: c);
Widget exTxt(String s, TextStyle st, [int max = 1]) =>
    Text(s, maxLines: max, overflow: .ellipsis, style: st);
TextStyle exSt(
  double s, [
  Color c = _C.ink,
  FontWeight w = .w500,
  double? h,
]) => _T.body(size: s, weight: w, color: c, height: h);
EdgeInsets exHv(double h, double v) => .symmetric(horizontal: h, vertical: v);
Widget exPad(Widget c, [double a = 15]) => Padding(padding: .all(a), child: c);
Widget exPadE(EdgeInsets p, Widget c) => Padding(padding: p, child: c);
Widget exIc(IconData i, [double s = 18, Color? c]) =>
    Icon(i, size: s, color: c);
Widget exClip(Widget c, [double r = 14]) =>
    ClipRRect(borderRadius: .circular(r), child: c);
Widget exSq(double d, Widget c, [double r = 14]) =>
    exClip(SizedBox.square(dimension: d, child: c), r);
Widget exBox(Widget c, Color bg, double r, {EdgeInsets? p, Color? b}) {
  final bd = b == null ? null : Border.all(color: b);
  final dec = BoxDecoration(color: bg, borderRadius: .circular(r), border: bd);
  return Container(padding: p, decoration: dec, child: c);
}

Widget exTap(Widget c, VoidCallback f, [double r = 18]) => Material(
  color: Colors.transparent,
  child: InkWell(borderRadius: .circular(r), onTap: f, child: c),
);
Widget exW(Widget c, [double? h]) =>
    SizedBox(width: .infinity, height: h, child: c);
Widget exCard0(Widget c) => bayHopCard(padding: .zero, clip: true, child: c);
Widget exBtn(String l, IconData i, VoidCallback f, [int k = 0]) => exW(
  switch (k) {
    1 => FilledButton.tonalIcon(onPressed: f, icon: Icon(i), label: Text(l)),
    2 => OutlinedButton.icon(onPressed: f, icon: Icon(i), label: Text(l)),
    _ => FilledButton.icon(onPressed: f, icon: Icon(i), label: Text(l)),
  },
);
Widget exImg(String? u, IconData i, [double? w, double? h, String? l]) =>
    ExploreNetworkImage(
      imageUrl: u,
      fallbackIcon: i,
      logicalWidth: w,
      logicalHeight: h,
      semanticLabel: l,
    );
Uri? _photo(_PC c, PlaceResult p, [(int, int) px = const (160, 160)]) =>
    p.primaryPhoto == null
    ? null
    : c.photoMediaUri(p.primaryPhoto!, maxWidthPx: px.$1, maxHeightPx: px.$2);
Future<PlaceEnrichment?> exEnrichOne(
  GooglePlacesClient cl,
  String? query, [
  (int, int) px = const (160, 160),
]) async {
  final q = query?.trim();
  if (q == null || q.isEmpty) return null;
  try {
    final res = await cl.searchText(query: q, maxResultCount: 1);
    if (res.isEmpty) return null;
    final p = res.first;
    return PlaceEnrichment(place: p, photoUri: _photo(cl, p, px));
  } on Object {
    return null;
  }
}

Widget exWpill(
  String l,
  double s, {
  EdgeInsets p = const .symmetric(horizontal: 10, vertical: 6),
  Color bg = _w22,
  Color? b,
  IconData? ic,
  double? mw,
}) => ExplorePill(
  label: l,
  bg: bg,
  fg: _w,
  borderColor: b,
  icon: ic,
  fontSize: s,
  padding: p,
  maxWidth: mw,
);
Widget exScrim(List<double> a) {
  final cs = [for (final x in a) Colors.black.withValues(alpha: x)];
  final g = LinearGradient(begin: .topCenter, end: .bottomCenter, colors: cs);
  return DecoratedBox(decoration: BoxDecoration(gradient: g));
}

Widget exChip(
  String l,
  VoidCallback f, {
  IconData? ic,
  Color? bg,
  TextStyle? st,
}) => ActionChip(
  avatar: ic == null ? null : exIc(ic, 16),
  label: Text(l),
  labelStyle: st,
  backgroundColor: bg,
  visualDensity: .compact,
  onPressed: f,
);
Widget exStrip(double h, int n, IndexedWidgetBuilder b) => n == 0
    ? const SizedBox.shrink()
    : ExploreChipStrip(height: h, itemCount: n, itemBuilder: b);

class PlaceEnrichment {
  const PlaceEnrichment({required this.place, this.photoUri});
  final PlaceResult place;
  final Uri? photoUri;
}

class ExPlaceEnricher extends StatefulWidget {
  const ExPlaceEnricher(
    this.query,
    this.builder, {
    this.client,
    this.maxPx = const (320, 320),
    super.key,
  });
  final String? query;
  final GooglePlacesClient? client;
  final (int, int) maxPx;
  final Widget Function(BuildContext, PlaceEnrichment?) builder;
  @override
  State<ExPlaceEnricher> createState() => _ExPlaceEnricherState();
}

class _ExPlaceEnricherState extends State<ExPlaceEnricher>
    with PlacesClientResolver<ExPlaceEnricher> {
  PlaceEnrichment? _e;
  int _tok = 0;
  @override
  _PC? get widgetPlacesClient => widget.client;
  @override
  void onPlacesClientReady() => unawaited(_load());
  @override
  void didUpdateWidget(covariant ExPlaceEnricher old) {
    super.didUpdateWidget(old);
    if (old.query?.trim() != widget.query?.trim()) {
      _e = null;
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    final t = ++_tok;
    final e = await exEnrichOne(placesClient, widget.query, widget.maxPx);
    if (mounted && t == _tok && e != null) setState(() => _e = e);
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _e);
}

bool isUnknownFact(String value) => value.trim().toLowerCase() == 'unknown';

class ExploreFactText extends StatelessWidget {
  const ExploreFactText(this.value, {this.style, this.prefix, super.key});
  final String value;
  final TextStyle? style;
  final String? prefix;
  @override
  Widget build(BuildContext context) {
    final (unk, b) = (isUnknownFact(value), style ?? exSt(12.5, _C.ink2));
    final st = unk
        ? b.copyWith(color: _C.muted, fontStyle: .italic, fontWeight: .w500)
        : b;
    final d = unk ? 'Unknown' : value;
    return Text(prefix == null ? d : '$prefix: $d', style: st);
  }
}

class ExploreFactRow extends StatelessWidget {
  const ExploreFactRow({
    required this.value,
    this.icon,
    this.label,
    this.mono = false,
    this.chip = false,
    this.expanded = true,
    this.iconSize,
    this.textStyle,
    super.key,
  });
  final String value;
  final IconData? icon;
  final String? label;
  final bool mono;
  final bool chip;
  final bool expanded;
  final double? iconSize;
  final TextStyle? textStyle;
  @override
  Widget build(BuildContext context) {
    final c = isUnknownFact(value) ? _C.faint : (mono ? _C.muted : _C.ink2);
    final def = mono ? _T.mono(size: 11.5, color: c) : exSt(13, c, .w600);
    final txt = ExploreFactText(value, prefix: label, style: textStyle ?? def);
    if (chip) return exBox(txt, _C.chipBg, 999, p: exHv(13, 7));
    if (icon == null) return txt;
    final ic = exIc(icon!, iconSize ?? (mono ? 14 : 16), _C.muted);
    final r = [ic, if (expanded) exE(txt) else txt];
    return Row(
      crossAxisAlignment: .start,
      mainAxisSize: expanded ? .max : .min,
      spacing: expanded ? 8 : 4,
      children: r,
    );
  }
}

class ExplorePill extends StatelessWidget {
  const ExplorePill({
    required this.label,
    this.bg = _C.chipBg,
    this.fg = _C.ink2,
    this.borderColor,
    this.icon,
    this.iconColor,
    this.fontSize = 11.5,
    this.padding = const .symmetric(horizontal: 10, vertical: 5),
    this.maxWidth,
    this.unknownAware = false,
    super.key,
  });
  final String label;
  final Color bg;
  final Color fg;
  final Color? borderColor;
  final IconData? icon;
  final Color? iconColor;
  final double fontSize;
  final EdgeInsets padding;
  final double? maxWidth;
  final bool unknownAware;
  @override
  Widget build(BuildContext context) {
    final (st, u, i) = (exSt(fontSize, fg, .w700, 1.05), unknownAware, icon);
    final t = u ? ExploreFactText(label, style: st) : exTxt(label, st);
    final ic = i == null ? null : exIc(i, fontSize + 1.5, iconColor ?? fg);
    final r = ic == null ? null : [ic, Flexible(child: t)];
    final c = r == null ? t : Row(mainAxisSize: .min, spacing: 6, children: r);
    final p = exBox(c, bg, 999, p: padding, b: borderColor);
    final bc = maxWidth == null ? null : BoxConstraints(maxWidth: maxWidth!);
    return bc == null ? p : ConstrainedBox(constraints: bc, child: p);
  }
}

class ExploreChipStrip extends StatelessWidget {
  const ExploreChipStrip({
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    super.key,
  });
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  @override
  Widget build(BuildContext context) {
    final lv = ListView.separated(
      scrollDirection: .horizontal,
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: itemBuilder,
    );
    final b = SizedBox(height: height, child: lv);
    return BayHopEdgeFadeChipStrip(child: b);
  }
}

class ExplorerOptionCard extends StatelessWidget {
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
  factory ExplorerOptionCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return ExplorerOptionCard(
      title: j.string(m['title'], 'Explore option'),
      subtitle: j.string(m['subtitle']),
      description: j.string(m['description']),
      badge: j.nullableString(m['badge']),
      query: j.string(m['query']),
      actionName: j.string(m['actionName'], 'explore_option'),
      category: j.nullableString(m['category']),
      durationMinutes: j.nullableInteger(m['durationMinutes']),
      distanceLabel: j.nullableString(m['distanceLabel']),
      priceLabel: j.nullableString(m['priceLabel']),
      imageUrl: j.nullableString(m['imageUrl']),
      imageAltText: j.nullableString(m['imageAltText']),
      placeQuery: j.nullableString(m['placeQuery']),
      onAction: exploreActionDispatcher(ctx),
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
  Widget build(BuildContext context) => ExPlaceEnricher(placeQuery, (_, e) {
    final pq = placeQuery?.trim();
    final hasPq = pq != null && pq.isNotEmpty;
    final url = hasPq ? e?.photoUri?.toString() : imageUrl;
    final m = durationMinutes;
    final det = [?distanceLabel, ?priceLabel, if ((m ?? 0) > 0) '$m min'];
    final ctx = <String, Object?>{
      'title': e?.place.displayName ?? title,
      'query': query,
      if (description.isNotEmpty) 'description': description,
      'category': ?(category ?? badge),
      'durationMinutes': ?m,
      'distanceLabel': ?distanceLabel,
      'priceLabel': ?priceLabel,
      if (hasPq) 'placeQuery': pq,
      if (!hasPq && imageUrl != null) 'imageUrl': imageUrl,
      if (e != null) 'place': e.place.toJson(),
    };
    final pic = exImg(url, PhosphorIconsRegular.compass, 74, 74, imageAltText);
    final bdg = badge == null ? null : BayHopChip(label: badge!);
    final body = exCol([
      exRowC([exE(exTxt(title, _T.bold15)), ?bdg], 8),
      if (subtitle.isNotEmpty) exTxt(subtitle, _T.muted, 2),
      if (description.isNotEmpty) exTxt(description, _T.ink2, 3),
      if (det.isNotEmpty)
        Text(
          det.join(' · '),
          style: _T.muted,
          maxLines: 1,
          overflow: .ellipsis,
        ),
    ], 4);
    final chv = exIc(PhosphorIconsRegular.caretRight, 18, _C.faint);
    final row = exRow([exSq(74, pic, 12), exE(body), chv], 12);
    final card = bayHopCard(padding: const .all(14), child: row);
    return exTap(card, () => onAction(actionName, ctx), 16);
  }, client: client);
}

class ExploreNetworkImage extends StatelessWidget {
  const ExploreNetworkImage({
    required this.imageUrl,
    required this.fallbackIcon,
    this.fallbackImageUrl,
    this.semanticLabel,
    this.logicalWidth,
    this.logicalHeight,
    super.key,
  });
  final String? imageUrl;
  final String? fallbackImageUrl;
  final IconData fallbackIcon;
  final String? semanticLabel;
  final double? logicalWidth;
  final double? logicalHeight;
  static const _fbDec = BoxDecoration(color: Color(0xFFE9E4DA));
  @override
  Widget build(BuildContext context) {
    final (p, s) = (_ok(imageUrl), _ok(fallbackImageUrl));
    if (p != null) return _img(context, p, s);
    return s != null ? _img(context, s) : _fb();
  }

  Widget _img(BuildContext ctx, String url, [String? alt]) {
    final (w, h) = (logicalWidth, logicalHeight);
    final d = w == null && h == null ? 1.0 : MediaQuery.devicePixelRatioOf(ctx);
    final cw = w != null && (h == null || w >= h) ? (w * d).round() : null;
    return Image.network(
      url,
      fit: .cover,
      semanticLabel: semanticLabel,
      cacheWidth: cw,
      cacheHeight: cw == null && h != null ? (h * d).round() : null,
      errorBuilder: (_, _, _) =>
          alt != null && alt != url ? _img(ctx, alt) : _fb(),
    );
  }

  Widget _fb() => DecoratedBox(
    decoration: _fbDec,
    child: Center(child: exIc(fallbackIcon, 24, _C.muted)),
  );
  static String? _ok(String? raw) =>
      isUsableExploreImageUrl(raw?.trim()) ? raw!.trim() : null;
}

enum ExplorePlaceSearchLayout { list, carousel, mosaic }

class ExplorePlaceSearch extends StatefulWidget {
  const ExplorePlaceSearch({
    required this.title,
    required this.onAction,
    this.query = '',
    this.layout = .list,
    this.includedType,
    this.latitude,
    this.longitude,
    this.radiusMeters,
    this.maxResultCount = 4,
    this.client,
    super.key,
  });
  factory ExplorePlaceSearch.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final ly = j.nullableString(m['layout']);
    return ExplorePlaceSearch(
      title: j.string(m['title'], 'Places'),
      query: j.string(m['query']),
      layout: ly == 'carousel' ? .carousel : (ly == 'mosaic' ? .mosaic : .list),
      includedType: j.nullableString(m['includedType']),
      latitude: j.nullableDouble(m['latitude']),
      longitude: j.nullableDouble(m['longitude']),
      radiusMeters: j.nullableDouble(m['radiusMeters']),
      maxResultCount: j.integer(m['maxResultCount'], fallback: 4).clamp(1, 8),
      onAction: exploreActionDispatcher(ctx),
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
  static final Widget _tScrim = exScrim(const [0.08, 0.18, 0.76]);
  MapPlaceOverlayController? _overlay;
  (List<PlaceResult>, Object?, bool) _s = (const [], null, true);
  int _loadToken = 0;
  @override
  _PC? get widgetPlacesClient => widget.client;
  @override
  void onPlacesClientReady() => unawaited(_load(notify: false));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = MapPlaceOverlayScope.maybeOf(context);
    if (next == _overlay) return;
    _overlay = next;
    if (!_s.$3 && _s.$2 == null) _publish(_s.$1);
  }

  @override
  void didUpdateWidget(covariant ExplorePlaceSearch old) {
    super.didUpdateWidget(old);
    if (_searchKey(old) != _searchKey(widget)) unawaited(_load());
  }

  Future<void> _load({bool notify = true}) async {
    final (tok, st) = (++_loadToken, (_s.$1, null, true));
    notify ? setState(() => _s = st) : _s = st;
    try {
      final res = _dedupePlaces(await _search());
      if (!mounted || tok != _loadToken) return;
      setState(() => _s = (res, null, false));
      _publish(res);
    } on Object catch (err) {
      if (!mounted || tok != _loadToken) return;
      setState(() => _s = (const [], err, false));
      _overlay?.clearSearchResults();
    }
  }

  void _publish(List<PlaceResult> r) =>
      _overlay?.showSearchResults(MapPlaceMarker.searchResultsFromPlaces(r));
  Future<List<PlaceResult>> _search() {
    final w = widget;
    final (la, ln, r) = (w.latitude, w.longitude, w.radiusMeters ?? 1600);
    final pt = la != null && ln != null;
    if (w.query.trim().isNotEmpty) {
      final b = !pt
          ? null
          : PlaceSearchCircle(latitude: la, longitude: ln, radiusMeters: r);
      return placesClient.searchText(
        query: w.query,
        maxResultCount: w.maxResultCount,
        includedType: w.includedType,
        locationBias: b,
      );
    }
    const err = 'A place query or location is required';
    if (!pt) throw const PlacesException(err);
    return placesClient.searchNearby(
      latitude: la,
      longitude: ln,
      radiusMeters: r,
      maxResultCount: w.maxResultCount,
      rankPreference: .distance,
      includedTypes: [?w.includedType],
    );
  }

  @override
  Widget build(BuildContext context) {
    const sk = BayHopSkeletonBar(width: .infinity, height: 54, radius: 12);
    final (res, err, loading) = _s;
    final t = exE(Text(widget.title, style: _T.bold15));
    final g = Text('Google', style: _T.faint);
    final hd = exRowC(
      [exIc(PhosphorIconsRegular.mapPin, 17, _C.accent), t, g],
      8,
    );
    final body = loading
        ? exCol(const [sk, sk], 8)
        : err != null
        ? ExploreNoteCard(text: '$err', tone: .warning)
        : res.isEmpty
        ? const ExploreNoteCard(text: 'No places found for this search.')
        : _buildResults(res);
    const attr = 'Places data from Google';
    final col = exCol([hd, body, Text(attr, style: exSt(11, _C.faint))], 10);
    return bayHopCard(padding: const .all(15), child: col);
  }

  Widget _buildResults(List<PlaceResult> res) {
    final ly = widget.layout;
    if (ly == .list) {
      return Column(
        crossAxisAlignment: .stretch,
        children: [
          for (var i = 0; i < res.length; i++) ...[
            if (i > 0)
              const Divider(height: 18, thickness: 1, color: _C.hairline),
            _card(res[i], inList: true),
          ],
        ],
      );
    }
    if (ly == .carousel) {
      final lv = ListView.separated(
        scrollDirection: .horizontal,
        itemCount: res.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (c, i) {
          final w = BayHopResponsive.carouselCardWidthFor(c);
          return SizedBox(width: w, child: _card(res[i], compact: true));
        },
      );
      return SizedBox(height: 224, child: lv);
    }
    final n = res.length;
    return LayoutBuilder(
      builder: (_, c) => exCol([
        if ((c.maxWidth.isFinite ? c.maxWidth : 320.0) < 380)
          for (var i = 0; i < n; i++)
            _tile(res[i], i == 0 ? 0 : 1, ar: i == 0 ? 1.35 : 1.55)
        else
          for (var s = 0; s < n; s += 5)
            _bento(res.sublist(s, (s + 5).clamp(0, n))),
      ], 8),
    );
  }

  Widget _bento(List<PlaceResult> g) {
    final (n, gl) = (g.length.clamp(1, 5) - 1, g.length);
    final sp = _bentoSpec[n].split(';');
    final sl = [for (final s in sp) s.split(',').map(double.parse).toList()];
    double e(double a) => a <= 0 ? 0 : 4;
    Widget item(int i, double mw, double mh) {
      final [x, y, w, h] = sl[i];
      final d = i == 0 ? 0 : (gl >= 5 || gl == 4 && i >= 2 ? 2 : 1);
      final (r, b) = (.99 - x - w, .99 - y - h);
      final p = EdgeInsets.fromLTRB(e(x), e(y), e(r), e(b));
      final rc = Rect.fromLTWH(x * mw, y * mh, w * mw, h * mh);
      return Positioned.fromRect(rect: rc, child: exPadE(p, _tile(g[i], d)));
    }

    Widget sb(BuildContext _, BoxConstraints c) => Stack(
      children: [for (var i = 0; i < gl; i++) item(i, c.maxWidth, c.maxHeight)],
    );
    final ar = const [1.6, 2.05, 1.6, 1.45, 1.55][n];
    final lb = LayoutBuilder(builder: sb);
    return AspectRatio(aspectRatio: ar, child: lb);
  }

  Widget _addBtn(PlaceResult p, {bool ov = false}) => ItineraryAddButton(
    actionContext: p.toJson(),
    onAdd: () => _act('add_itinerary_stop', p),
    overlayStyle: ov,
  );
  List<String> _labels(PlaceResult p) => [?_dist(p), ...p.metadata, ...p.tags];
  Widget _tile(PlaceResult p, int d, {double? ar}) {
    final ph = _photo(placesClient, p);
    final attr = p.primaryPhoto?.attributionLabel;
    Widget inner(BuildContext _, BoxConstraints c) {
      final (w, h) = (c.maxWidth, c.maxHeight);
      final cmp = d == 2 || w < 158 || h < 140;
      final (vis, ins) = (_labels(p).take(3 - d).toList(), cmp ? 8.0 : 10.0);
      final showL = vis.isNotEmpty && w >= 130 && h >= (cmp ? 132 : 158);
      final mw = w - ins * 2;
      final pills = [
        for (final l in vis) exWpill(l, 10.5, p: exHv(8, 5), b: _w22, mw: mw),
      ];
      final nSt = exSt([16.5, 14.0, 12.5][d], _w, .w900, 1.08);
      final aSt = exSt(11.5, const Color(0xD6FFFFFF));
      final addr = p.formattedAddress;
      final foot = Column(
        mainAxisAlignment: .end,
        crossAxisAlignment: .start,
        spacing: 4,
        children: [
          exTxt(p.displayName, nSt, d == 0 && h >= 190 ? 2 : 1),
          if (!cmp && addr != null && h >= 170) exTxt(addr, aSt),
          if (showL) exWrap(pills, 5),
        ],
      );
      const apBg = Color(0x75000000);
      final ap = exWpill('Photo: $attr', 9.5, p: exHv(7, 4), bg: apBg);
      final u = ph?.toString();
      final img = exImg(u, PhosphorIconsRegular.mapPin, w, h, p.displayName);
      final ok = ph != null && attr != null && w >= 170 && h >= 150;
      final apP = ok ? Positioned(top: 8, left: 8, right: 50, child: ap) : null;
      final addP = Positioned(top: 8, right: 8, child: _addBtn(p, ov: true));
      final ftP = Positioned.fill(child: exPad(foot, ins));
      return Stack(fit: .expand, children: [img, _tScrim, ftP, ?apP, addP]);
    }

    final box = exClip(LayoutBuilder(builder: inner));
    final tile = exTap(box, () => _act('explore_place', p), 14);
    return ar == null ? tile : AspectRatio(aspectRatio: ar, child: tile);
  }

  Widget _card(PlaceResult p, {bool compact = false, bool inList = false}) {
    final all = _labels(p);
    final ls = compact ? all.take(3).toList() : all.take(4).toList();
    final ph = _photo(placesClient, p);
    final attr = p.primaryPhoto?.attributionLabel;
    final tTx = exTxt('Photo: $attr', exSt(9, _w, .w700));
    final tag = exBox(tTx, const Color(0x8F000000), 0, p: exHv(4, 2));
    final img = exImg(ph?.toString(), PhosphorIconsRegular.mapPin, 76, 76);
    final hasA = ph != null && attr != null;
    final att = hasA ? Align(alignment: .bottomLeft, child: tag) : null;
    final stack = Stack(fit: .expand, children: [img, ?att]);
    final text = exCol([
      exTxt(p.displayName, _T.bold),
      if (p.formattedAddress case final a?) exTxt(a, _T.muted, compact ? 1 : 2),
      if (ls.isNotEmpty)
        Text(
          ls.join(' · '),
          maxLines: 1,
          overflow: .ellipsis,
          style: _T.faint,
        ),
    ], 3);
    final pt = exPadE(exHv(0, 2), text);
    final tap = exTap(pt, () => _act('explore_place', p), 10);
    final row = exRow([exSq(76, stack, 11), exE(tap), _addBtn(p)], 11);
    if (inList) return row;
    return exBox(row, _cardBg, 14, p: const .all(12), b: _C.hairline);
  }

  void _act(String n, PlaceResult p) => widget.onAction(n, p.toJson());
  String? _dist(PlaceResult p) {
    final (a, b) = (widget.latitude, widget.longitude);
    final (c, d) = (p.latitude, p.longitude);
    if (a == null || b == null || c == null || d == null) return null;
    final p1 = LocationCoordinate(latitude: a, longitude: b);
    final p2 = LocationCoordinate(latitude: c, longitude: d);
    return '${formatDistanceMeters(p1.distanceTo(p2))} away';
  }
}

const _bentoSpec = [
  '0,0,1,1',
  '0,0,.58,1;.58,0,.42,1',
  '0,0,.58,1;.58,0,.42,.5;.58,.5,.42,.5',
  '0,0,.58,.64;.58,0,.42,.64;0,.64,.34,.36;.34,.64,.66,.36',
  '0,0,.5,1;.5,0,.25,.5;.75,0,.25,.5;.5,.5,.25,.5;.75,.5,.25,.5',
];

enum ExploreNoteTone { neutral, warning }

class ExploreNoteCard extends StatelessWidget {
  const ExploreNoteCard({required this.text, this.tone = .neutral, super.key});
  final String text;
  final ExploreNoteTone tone;
  @override
  Widget build(BuildContext context) =>
      bayHopNoteBanner(text, warning: tone == .warning);
}

String _searchKey(ExplorePlaceSearch w) =>
    '${w.title}|${w.query}|${w.layout.name}|${w.includedType}|'
    '${w.latitude}|${w.longitude}|${w.radiusMeters}|${w.maxResultCount}';
List<PlaceResult> _dedupePlaces(Iterable<PlaceResult> results) {
  final (seen, out) = (<String>{}, <PlaceResult>[]);
  String? norm(String? s) {
    final v = s?.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return (v == null || v.isEmpty) ? null : v;
  }

  for (final p in results) {
    final (id, t) = (norm(p.id), norm(p.displayName));
    final a = norm(p.formattedAddress);
    final ks = [if (id != null) 'id:$id', if (t != null) 'txt:$t|${a ?? ''}'];
    if (ks.isNotEmpty && ks.any(seen.contains)) continue;
    out.add(p);
    seen.addAll(ks);
  }
  return out;
}

class BayHopEdgeFadeChipStrip extends StatelessWidget {
  const BayHopEdgeFadeChipStrip({
    required this.child,
    this.fadeColor = _C.bgTop,
    this.fadeWidth = 22,
    super.key,
  });
  final Widget child;
  final Color fadeColor;
  final double fadeWidth;
  @override
  Widget build(BuildContext context) {
    final cs = [fadeColor, fadeColor.withValues(alpha: 0)];
    Widget f(Alignment a, Alignment b) {
      final g = LinearGradient(begin: a, end: b, colors: cs);
      final d = DecoratedBox(decoration: BoxDecoration(gradient: g));
      return SizedBox(width: fadeWidth, child: d);
    }

    final l = f(.centerLeft, .centerRight);
    final r = f(.centerRight, .centerLeft);
    final ov = IgnorePointer(child: exRowS([l, const Spacer(), r]));
    final p = Positioned.fill(child: ov);
    return Stack(children: [child, p]);
  }
}

class ItineraryAddButton extends StatelessWidget {
  const ItineraryAddButton({
    required this.actionContext,
    required this.onAdd,
    this.tooltip = 'Add to itinerary',
    this.overlayStyle = false,
    super.key,
  });
  final Map<String, Object?> actionContext;
  final VoidCallback onAdd;
  final String tooltip;
  final bool overlayStyle;
  static const _sq = Size.square(36);
  static final ButtonStyle _ovSt = IconButton.styleFrom(
    backgroundColor: const Color(0xF0FFFFFF),
    foregroundColor: _C.ink,
    fixedSize: _sq,
    minimumSize: _sq,
    padding: .zero,
  );
  static const _bDec = BoxDecoration(
    color: _C.accent,
    shape: .circle,
    boxShadow: [
      BoxShadow(color: Color(0x1E161513), blurRadius: 6, offset: Offset(0, 2)),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final sc = ItineraryScope.maybeOf(context);
    final added = sc?.containsActionContext(actionContext) ?? false;
    final sz = overlayStyle ? 36.0 : 38.0;
    final ic = exIc(PhosphorIconsBold.check, 18, _w);
    final b = Container(width: sz, height: sz, decoration: _bDec, child: ic);
    final box = SizedBox.square(dimension: 46, child: Center(child: b));
    const k = ValueKey('added');
    final ch = overlayStyle ? b : box;
    final child = added
        ? Tooltip(key: k, message: 'In itinerary', child: ch)
        : IconButton.filledTonal(
            key: const ValueKey('not-added'),
            tooltip: tooltip,
            onPressed: onAdd,
            style: overlayStyle
                ? _ovSt
                : IconButton.styleFrom(
                    backgroundColor: _C.surfaceSubtle,
                    foregroundColor: _C.ink,
                    side: const BorderSide(color: _C.hairline),
                  ),
            icon: Icon(
              PhosphorIconsBold.plus,
              size: overlayStyle ? 18 : 17,
            ),
          );
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
      child: child,
    );
  }
}
