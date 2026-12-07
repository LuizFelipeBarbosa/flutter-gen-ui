import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

Future<void> showCitySearchSheet(
  BuildContext context, {
  required SelectedCityController cityController,
  required OpenMeteoGeocodingClient geocodingClient,
  ReverseGeocodingClient? reverseGeocodingClient,
  ValueListenable<LocationSnapshot>? location,
}) => showBayHopModalSheet(
  context,
  CitySearchSheet(
    cityController: cityController,
    geocodingClient: geocodingClient,
    reverseGeocodingClient: reverseGeocodingClient,
    location: location,
  ),
);

class CitySearchSheet extends StatefulWidget {
  const CitySearchSheet({
    required this.cityController,
    required this.geocodingClient,
    this.reverseGeocodingClient,
    this.location,
    super.key,
  });
  final SelectedCityController cityController;
  final OpenMeteoGeocodingClient geocodingClient;
  final ReverseGeocodingClient? reverseGeocodingClient;
  final ValueListenable<LocationSnapshot>? location;
  @override
  State<CitySearchSheet> createState() => _CitySearchSheetState();
}

class _CitySearchSheetState extends State<CitySearchSheet> {
  static const _prog = CircularProgressIndicator(strokeWidth: 2);
  late final _ctrl = TextEditingController()..addListener(_onQuery);
  Timer? _debounce;
  String _lastText = '';
  bool _locLoading = false;
  Object _res = const <GeocodedCity>[];
  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _pick(SelectedCity c) {
    widget.cityController.value = c;
    Navigator.of(context).pop();
  }

  void _onQuery() {
    final q = _ctrl.text;
    if (q == _lastText) return;
    _lastText = q;
    _debounce?.cancel();
    if (q.trim().isEmpty) return setState(() => _res = const <GeocodedCity>[]);
    setState(() => _res = true);
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(q));
  }

  Future<void> _search(String query) async {
    final t = query.trim();
    setState(() => _res = true);
    try {
      final r = await widget.geocodingClient.searchCities(t);
      if (mounted && _ctrl.text.trim() == t) setState(() => _res = r);
    } on Object {
      if (mounted && _ctrl.text.trim() == t) setState(() => _res = false);
    }
  }

  Future<void> _useMyLocation(BuildContext snackContext) async {
    final c = widget.location?.value.fix?.coordinate;
    if (c == null) {
      const m = 'Location unavailable — search for a city instead.';
      ScaffoldMessenger.of(snackContext)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text(m)));
      return;
    }
    setState(() => _locLoading = true);
    ReverseGeocodedPlace? pl;
    try {
      final rc = widget.reverseGeocodingClient;
      pl = await rc?.lookup(latitude: c.latitude, longitude: c.longitude);
    } on Object {
      pl = null;
    } finally {
      if (mounted) setState(() => _locLoading = false);
    }
    if (!mounted) return;
    final lbl = pl?.bestCityLabel;
    final city = SelectedCity(
      name: lbl ?? 'Your area',
      isApproximate: lbl == null,
      latitude: c.latitude,
      longitude: c.longitude,
      countryCode: pl?.countryCode,
    );
    _pick(city);
  }

  Widget _spin(double s) => SizedBox.square(dimension: s, child: _prog);
  Widget _msg(String t) => Center(
    child: exPad(Text(t, textAlign: .center, style: BayHopText.muted), 18),
  );
  Widget _tile(
    IconData i,
    Widget t,
    VoidCallback? f, {
    Widget? s,
    Widget? r,
    Color? iconColor,
  }) => ListTile(
    leading: Icon(i, size: 19, color: iconColor ?? BayHopColors.ink2),
    title: t,
    subtitle: s,
    trailing: r,
    onTap: f,
  );
  @override
  Widget build(BuildContext context) {
    final cc = widget.cityController;
    Widget bChip(BuildContext _, SelectedCity? s, Widget? _) => s == null
        ? const SizedBox.shrink()
        : Chip(
            label: Text('Exploring ${s.displayLabel}'),
            onDeleted: () => cc.value = null,
          );
    const ic = Icon(
      PhosphorIconsRegular.magnifyingGlass,
      size: 18,
      color: BayHopColors.muted,
    );
    const dec = InputDecoration(hintText: 'Search any city…', prefixIcon: ic);
    final f = TextField(controller: _ctrl, autofocus: true, decoration: dec);
    final ttl = Text('Explore a city', style: BayHopText.display(size: 19));
    final chip = ValueListenableBuilder(valueListenable: cc, builder: bChip);
    final hCol = exCol([const BayHopSheetHandle(), ttl, chip, f], 8);
    final head = exPadE(exHv(16, 10), hCol);
    final tr = _locLoading ? _spin(16) : null;
    const lb = Text('Use my location');
    const dv = Divider(height: 1, color: BayHopColors.hairline);
    Widget body(BuildContext innerCtx, ScrollController sc) {
      final loc = _tile(
        PhosphorIconsRegular.crosshair,
        lb,
        _locLoading ? null : () => _useMyLocation(innerCtx),
        r: tr,
        iconColor: BayHopColors.teal,
      );
      return exColS([head, loc, dv, exE(_results(sc))]);
    }

    const key = ValueKey('city-search-sheet');
    return BayHopModalSheetFrame(scaffoldKey: key, builder: body);
  }

  Widget _results(ScrollController sc) {
    final q = _ctrl.text.trim();
    if (_res == false) return _msg('City search is unavailable right now.');
    if (_res == true) return Center(child: _spin(20));
    if (q.isEmpty) return _msg('Search for a city to start exploring.');
    final list = _res as List<GeocodedCity>;
    if (list.isEmpty) return _msg('No cities found for "$q"');
    final st = exSt(14.5, BayHopColors.ink, .w600);
    Widget row(GeocodedCity c) {
      final sub = [?c.admin1, ?c.country].join(', ');
      final city = SelectedCity(
        name: c.name,
        admin1: c.admin1,
        country: c.country,
        countryCode: c.countryCode,
        latitude: c.latitude,
        longitude: c.longitude,
        timezone: c.timezone,
      );
      final s = sub.isEmpty ? null : Text(sub, style: BayHopText.muted);
      final t = Text(c.name, style: st);
      return _tile(PhosphorIconsRegular.buildings, t, () => _pick(city), s: s);
    }

    const pad = EdgeInsets.fromLTRB(8, 4, 8, 12);
    final kids = [for (final c in list) row(c)];
    return ListView(controller: sc, padding: pad, children: kids);
  }
}
