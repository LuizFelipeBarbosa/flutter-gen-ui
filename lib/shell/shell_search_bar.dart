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

typedef _C = BayHopColors;
typedef _T = BayHopText;
const _aiBg = Color(0x22A855F7);
BoxShadow _sh(int c, double b, double y) =>
    .new(color: Color(c), blurRadius: b, offset: Offset(0, y));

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
  static const _sp = CircularProgressIndicator(strokeWidth: 2.2);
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
    final hs = exSt(16, _C.muted);
    final dec = InputDecoration.collapsed(hintText: hint, hintStyle: hs);
    final tf = TextField(
      key: const ValueKey('shell-search-field'),
      controller: _w.controller,
      focusNode: _focus,
      enabled: !_w.isProcessing,
      textInputAction: .search,
      onSubmitted: _pick,
      style: exSt(16),
      decoration: dec,
    );
    final row = exRowC([const BayHopLogo(size: 23), exE(tf), _trailing()], 10);
    final inner = exPadE(const .fromLTRB(18, 0, 8, 0), row);
    final pill = BayHopFrostedSurface(
      borderRadius: const .all(.circular(999)),
      blur: 18,
      opacity: 0.64,
      borderOpacity: 0.75,
      boxShadow: [_sh(0x29121C26, 20, 6), _sh(0x1A121C26, 3, 1)],
      child: SizedBox(height: 54, child: inner),
    );
    final ch = [
      pill,
      if (_focus.hasFocus)
        if (_w.mode == .transit) _transitSug() else _exploreSug(context, city),
    ];
    return TextFieldTapRegion(child: exColS(ch, 10));
  }

  Widget _trailing() => _w.isProcessing
      ? exPad(const SizedBox.square(dimension: 18, child: _sp), 10)
      : _w.controller.text.isEmpty
      ? const SizedBox(width: 10)
      : IconButton(
          tooltip: 'Clear',
          onPressed: _w.controller.clear,
          icon: exIc(Icons.close_rounded, 20, _C.muted),
        );
  Widget _transitSug() => TransitIdleContentBuilder(
    locationController: _w.locationController,
    itineraryController: _w.itineraryController,
    builder: (_, c) => _panel('TRY ASKING', [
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
    final box = BayHopResponsive.actionIconBoxFor(context);
    final st = exSt(14.5, _C.ink, .w600);
    final p = city == null ? 'Choose a city' : 'Exploring ${city.displayLabel}';
    const s0 = 'Search any city in the world';
    final s = city == null ? s0 : 'Tap to switch city';
    const sh = RoundedRectangleBorder(borderRadius: .all(.circular(15)));
    final ic = exIc(Icons.auto_awesome_rounded, 18, _C.aiPurple);
    final bg = exBox(SizedBox.square(dimension: box, child: ic), _aiBg, 11);
    return _panel('TRY EXPLORING', [
      if (_w.onPickCity case final f?)
        ListTile(
          key: const ValueKey('search-suggestion-pick-city'),
          dense: true,
          shape: sh,
          leading: exIc(Icons.location_city_rounded, 20, _C.aiBlue),
          title: Text(p, style: st),
          subtitle: Text(s, style: _T.muted),
          onTap: () => _run(f),
        ),
      for (final (i, x) in exploreStarterSuggestions.indexed)
        KeyedSubtree(
          key: ValueKey('search-suggestion-explore-$i'),
          child: exTap(
            exPad(exRowC([bg, exE(exTxt(x.title, st))], 12), 11),
            () => _pick(x.title),
            15,
          ),
        ),
    ]);
  }

  Widget _panel(String label, List<Widget> children) {
    const mark = BayHopWordmark(markSize: 20, fontSize: 16, gap: 9);
    final hdr = exRowC([mark, const Spacer(), Text(label, style: _T.label)]);
    final top = exPadE(const .fromLTRB(12, 10, 12, 8), hdr);
    final body = exPad(exColS([top, ...children]), 6);
    final sh = [_sh(0x33121C26, 36, 14)];
    return BayHopFrostedSurface(opacity: 0.9, boxShadow: sh, child: body);
  }
}
