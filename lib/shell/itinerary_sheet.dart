import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const _r14 = BorderRadius.all(.circular(14));
const _emptyMsg =
    'Save stops from Explore to build a trip. Saved places appear as '
    'numbered pins on the map and can be routed together.';
const _bd = Border.fromBorderSide(BorderSide(color: _C.hairline));
const _dec = BoxDecoration(color: _C.surface, borderRadius: _r14, border: _bd);
Widget _ib(String tip, IconData i, VoidCallback f, [Color? c, Key? k]) =>
    IconButton(key: k, tooltip: tip, onPressed: f, icon: exIc(i, 19, c));
VoidCallback _pop(BuildContext c, VoidCallback f) => () {
  Navigator.pop(c);
  f();
};

Future<void> showItinerarySheet(
  BuildContext context, {
  required ItineraryController controller,
  MapFocusController? mapFocus,
  VoidCallback? onRoute,
  ValueChanged<ItineraryStop>? onDirections,
}) => showBayHopModalSheet(
  context,
  ItinerarySheet(
    controller: controller,
    mapFocus: mapFocus,
    onRoute: onRoute,
    onDirections: onDirections,
  ),
);

class ItinerarySheet extends StatelessWidget {
  const ItinerarySheet({
    required this.controller,
    this.mapFocus,
    this.onRoute,
    this.onDirections,
    super.key,
  });
  final ItineraryController controller;
  final MapFocusController? mapFocus;
  final VoidCallback? onRoute;
  final ValueChanged<ItineraryStop>? onDirections;
  @override
  Widget build(BuildContext context) => BayHopModalSheetFrame(
    scaffoldKey: const ValueKey('itinerary-sheet'),
    initialChildSize: 0.6,
    minChildSize: 0.35,
    builder: (_, sc) => ValueListenableBuilder<List<ItineraryStop>>(
      valueListenable: controller,
      builder: (ctx, stops, _) {
        final n = stops.length;
        final mins = stops.fold<int>(0, (s, x) => s + x.durationMinutes);
        void clear() => _confirmClear(ctx, n);
        final titleAndChips = Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Itinerary', style: _T.display(size: 19)),
            if (n > 0) BayHopChip(label: n == 1 ? '1 stop' : '$n stops'),
            if (n > 0) BayHopChip(label: j.formatDurationCompact(mins)),
          ],
        );
        final row = exRowC([
          Expanded(child: titleAndChips),
          if (n > 0) TextButton(onPressed: clear, child: const Text('Clear')),
        ], 8);
        final hCol = Column(children: [const BayHopSheetHandle(), row]);
        final hdr = exPadE(const .fromLTRB(16, 8, 8, 6), hCol);
        final emptySt = exSt(14, _C.muted, .w500, 1.45);
        final list = n == 0
            ? ListView(
                controller: sc,
                padding: const EdgeInsets.all(20),
                children: [
                  const SizedBox(height: 24),
                  exCol([
                    exIc(PhosphorIconsRegular.bookmarkSimple, 26, _C.faint),
                    Text(_emptyMsg, style: emptySt),
                  ], 10),
                ],
              )
            : ReorderableListView.builder(
                scrollController: sc,
                buildDefaultDragHandles: false,
                padding: const .fromLTRB(14, 4, 14, 8),
                itemCount: n,
                onReorderItem: controller.reorder,
                itemBuilder: (c, i) => _tile(c, stops[i], i),
              );
        const rk = ValueKey('itinerary-route-trip');
        const ri = Icon(PhosphorIconsBold.path, size: 17);
        const rl = Text('Route this trip');
        final f = onRoute == null ? null : _pop(ctx, onRoute!);
        final b = FilledButton.icon(key: rk, onPressed: f, icon: ri, label: rl);
        final rPad = exPadE(const .fromLTRB(16, 8, 16, 12), b);
        final ok = n > 0 && onRoute != null;
        final route = ok ? SafeArea(top: false, child: rPad) : null;
        return exColS([hdr, exE(list), ?route]);
      },
    ),
  );
  Widget _tile(BuildContext ctx, ItineraryStop s, int i) {
    final (lat, lng) = (s.latitude, s.longitude);
    final ok = lat != null && lng != null;
    void focus() => mapFocus!.focus(.new(latitude: lat!, longitude: lng!));
    void dir() => onDirections!(s);
    final onTap = ok && mapFocus != null ? _pop(ctx, focus) : null;
    final d = ok && onDirections != null ? _pop(ctx, dir) : null;
    final lines = [
      exTxt(s.title, _T.bold),
      if (s.address case final a?) exTxt(a, _T.muted),
    ];
    const di = PhosphorIconsRegular.navigationArrow;
    final dk = ValueKey('itinerary-directions-${s.localId}');
    final dBtn = d == null ? null : _ib('Directions', di, d, _C.teal, dk);
    final rBtn = _ib(
      'Remove',
      PhosphorIconsRegular.x,
      () => _remove(ctx, s),
      _C.muted,
    );
    final gi = exIc(PhosphorIconsRegular.dotsSixVertical, 18, _C.faint);
    final grip = exPadE(exHv(8, 10), gi);
    final p = _pin(i + 1, hollow: onTap == null);
    final info = exE(exCol(lines, 2));
    final drag = ReorderableDragStartListener(index: i, child: grip);
    final ch = [p, const SizedBox(width: 12), info, ?dBtn, rBtn, drag];
    final body = exPadE(const .fromLTRB(12, 10, 4, 10), Row(children: ch));
    final tap = InkWell(borderRadius: _r14, onTap: onTap, child: body);
    final m = Material(color: Colors.transparent, child: tap);
    final sk = ValueKey('itinerary-stop-${s.localId}');
    const mg = EdgeInsets.only(bottom: 8);
    return Container(key: sk, margin: mg, decoration: _dec, child: m);
  }

  Widget _pin(int n, {required bool hollow}) {
    final fg = hollow ? _C.muted : _w;
    final st = _T.mono(weight: .w800, color: fg);
    final dec = BoxDecoration(
      color: hollow ? Colors.transparent : _C.accent,
      shape: .circle,
      border: .all(color: hollow ? _C.faintLine : _w, width: 1.5),
    );
    final c = Center(child: Text('$n', style: st));
    return Container(width: 26, height: 26, decoration: dec, child: c);
  }

  void _remove(BuildContext ctx, ItineraryStop stop) {
    final r = controller.removeStop(stop.localId);
    if (r == null) return;
    void undo() => controller.insertStop(r.$2, r.$1);
    final act = SnackBarAction(label: 'Undo', onPressed: undo);
    final bar = SnackBar(content: Text('Removed ${r.$1.title}'), action: act);
    ScaffoldMessenger.of(ctx)
      ..hideCurrentSnackBar()
      ..showSnackBar(bar);
  }

  Future<void> _confirmClear(BuildContext ctx, int n) async {
    final lbl = n == 1 ? '1 saved stop' : '$n saved stops';
    Widget dlg(BuildContext d) {
      void no() => Navigator.pop(d, false);
      void yes() => Navigator.pop(d, true);
      final c = TextButton(onPressed: no, child: const Text('Cancel'));
      final y = FilledButton(onPressed: yes, child: const Text('Clear'));
      const t = Text('Clear itinerary?');
      final m = Text('This removes $lbl.');
      return AlertDialog(title: t, content: m, actions: [c, y]);
    }

    final ok = await showDialog<bool>(context: ctx, builder: dlg);
    if (ok ?? false) controller.clear();
  }
}
