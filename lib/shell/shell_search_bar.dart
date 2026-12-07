import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/bayhop_mode.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/transit_sheet_content.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;

const List<IconData> _exploreStarterIcons = [
  PhosphorIconsRegular.compass,
  PhosphorIconsRegular.cloudRain,
  PhosphorIconsRegular.forkKnife,
  PhosphorIconsRegular.ticket,
];

class ShellSearchBar extends StatefulWidget {
  const ShellSearchBar({
    required this.controller,
    required this.mode,
    required this.isProcessing,
    required this.onSend,
    required this.onRouteSavedItinerary,
    required this.locationController,
    required this.itineraryController,
    this.cityListenable,
    this.onPickCity,
    super.key,
  });
  final TextEditingController controller;
  final BayHopMode mode;
  final bool isProcessing;
  final ValueChanged<String> onSend;
  final VoidCallback onRouteSavedItinerary;
  final UserLocationController locationController;
  final ItineraryController? itineraryController;
  final ValueListenable<SelectedCity?>? cityListenable;
  final VoidCallback? onPickCity;
  @override
  State<ShellSearchBar> createState() => _State();
}

class _State extends State<ShellSearchBar> {
  static const _sp = CircularProgressIndicator(strokeWidth: 2);
  ShellSearchBar get _w => widget;
  late final _focus = FocusNode()..addListener(_onChanged);
  @override
  void initState() {
    super.initState();
    _swap(null, _w.controller);
    _swap(null, _w.cityListenable);
  }

  void _swap(Listenable? a, Listenable? b) {
    if (a == b) return;
    a?.removeListener(_onChanged);
    b?.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant ShellSearchBar old) {
    super.didUpdateWidget(old);
    _swap(old.controller, _w.controller);
    _swap(old.cityListenable, _w.cityListenable);
  }

  @override
  void dispose() {
    _swap(_w.controller, null);
    _swap(_w.cityListenable, null);
    _focus.dispose();
    super.dispose();
  }

  void _onChanged() => setState(() {});
  void _run(VoidCallback f) {
    _focus.unfocus();
    f();
  }

  void _pick(String q) => _run(() => _w.onSend(q));
  @override
  Widget build(BuildContext context) {
    final city = _w.cityListenable?.value;
    final eh = city == null ? 'Explore anywhere…' : 'Explore ${city.name}…';
    final hint = _w.mode == .transit ? 'Where to?' : eh;
    final hs = exSt(15.5, _C.muted);
    final dec = InputDecoration(
      hintText: hint,
      hintStyle: hs,
      isCollapsed: true,
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      disabledBorder: InputBorder.none,
      contentPadding: EdgeInsets.zero,
    );
    final tf = TextField(
      key: const ValueKey('shell-search-field'),
      controller: _w.controller,
      focusNode: _focus,
      enabled: !_w.isProcessing,
      textInputAction: .search,
      onSubmitted: _pick,
      style: exSt(15.5, _C.ink, .w600),
      decoration: dec,
    );
    final row = exRowC([const BayHopLogo(size: 22), exE(tf), _trailing()], 10);
    final inner = exPadE(const .fromLTRB(15, 0, 6, 0), row);
    final bar = BayHopSurface(
      borderColor: _focus.hasFocus ? _C.ink : _C.border,
      child: SizedBox(height: 52, child: inner),
    );
    final ch = [
      bar,
      if (_focus.hasFocus)
        if (_w.mode == .transit)
          _transitSug(context)
        else
          _exploreSug(context, city),
    ];
    return TextFieldTapRegion(child: exColS(ch, 8));
  }

  Widget _trailing() {
    if (_w.isProcessing) {
      return exPad(const SizedBox.square(dimension: 18, child: _sp), 10);
    }
    final text = _w.controller.text;
    if (text.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(right: 10),
        child: Icon(
          PhosphorIconsRegular.magnifyingGlass,
          size: 18,
          color: _C.muted,
        ),
      );
    }
    final canSubmit = text.trim().isNotEmpty;
    return Row(
      mainAxisSize: .min,
      children: [
        IconButton(
          tooltip: 'Clear',
          visualDensity: .compact,
          onPressed: _w.controller.clear,
          icon: exIc(PhosphorIconsRegular.x, 18, _C.muted),
        ),
        if (canSubmit)
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: Material(
              color: _C.ink,
              borderRadius: .circular(10),
              child: InkWell(
                key: const ValueKey('shell-search-submit'),
                borderRadius: .circular(10),
                onTap: () => _pick(text),
                child: const SizedBox.square(
                  dimension: 34,
                  child: Icon(
                    PhosphorIconsBold.arrowRight,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _transitSug(BuildContext context) => TransitIdleContentBuilder(
    locationController: _w.locationController,
    itineraryController: _w.itineraryController,
    cityListenable: _w.cityListenable,
    builder: (_, c) => _panel(context, 'QUICK ROUTES', [
      for (final a in c.actions)
        TransitIdleActionTile(
          key: ValueKey('search-suggestion-${a.actionKey}'),
          action: a,
          onTap: () => _run(
            a.actionKey == 'route_saved_itinerary'
                ? _w.onRouteSavedItinerary
                : () => _w.onSend(a.query),
          ),
        ),
    ]),
  );

  Widget _exploreSug(BuildContext context, SelectedCity? city) {
    final st = exSt(14, _C.ink, .w600);
    final p = city == null ? 'Choose a city' : 'Exploring ${city.displayLabel}';
    const s0 = 'Search any city in the world';
    final s = city == null ? s0 : 'Switch city';
    final rows = <Widget>[
      if (_w.onPickCity case final f?)
        exTap(
          exPadE(
            exHv(12, 11),
            exRowC([
              exIc(PhosphorIconsRegular.buildings, 18, _C.teal),
              exE(exCol([Text(p, style: st), Text(s, style: _T.muted)], 1)),
              exIc(PhosphorIconsRegular.caretRight, 15, _C.faint),
            ], 11),
          ),
          () => _run(f),
          12,
        ),
      for (final (i, x) in exploreStarterSuggestions.indexed)
        KeyedSubtree(
          key: ValueKey('search-suggestion-explore-$i'),
          child: exTap(
            exPadE(
              exHv(12, 11),
              exRowC([
                exIc(
                  _exploreStarterIcons[i % _exploreStarterIcons.length],
                  18,
                  _C.ink2,
                ),
                exE(exTxt(x.title, st)),
                exIc(PhosphorIconsRegular.caretRight, 15, _C.faint),
              ], 11),
            ),
            () => _pick(x.title),
            12,
          ),
        ),
    ];
    if (_w.onPickCity != null && rows.isNotEmpty) {
      rows[0] = KeyedSubtree(
        key: const ValueKey('search-suggestion-pick-city'),
        child: rows[0],
      );
    }
    return _panel(context, 'EXPLORE IDEAS', rows);
  }

  Widget _panel(BuildContext context, String label, List<Widget> children) {
    const mark = BayHopWordmark(markSize: 18, fontSize: 15, gap: 8);
    final hdr = exRowC([mark, const Spacer(), Text(label, style: _T.label)]);
    final top = exPadE(const .fromLTRB(14, 11, 14, 8), hdr);
    final divided = <Widget>[
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0)
          const Divider(
            height: 1,
            thickness: 1,
            indent: 14,
            endIndent: 14,
            color: _C.hairline,
          ),
        children[i],
      ],
    ];
    final body = exColS([
      top,
      const Divider(height: 1, thickness: 1, color: _C.hairline),
      ...divided,
    ]);
    final mq = MediaQuery.of(context);
    final avail = (mq.size.height - mq.viewInsets.bottom - mq.padding.top - 96)
        .clamp(120.0, 460.0);
    return BayHopSurface(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: avail),
        child: SingleChildScrollView(child: body),
      ),
    );
  }
}
