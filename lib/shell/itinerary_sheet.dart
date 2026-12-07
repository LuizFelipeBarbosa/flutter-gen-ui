import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const _r15 = BorderRadius.all(.circular(15));
const _emptyMsg =
    'Add places from generated result cards in Explore. Saved stops show as '
    'numbered pins on the map and can be routed as one trip.';
const _pc = Color(0x2E5A4BE0);
const _pinSh = [BoxShadow(color: _pc, blurRadius: 8, offset: .new(0, 2))];
const _bd = Border.fromBorderSide(BorderSide(color: _C.hairline));
const _dec = BoxDecoration(color: _C.bgTop, borderRadius: _r15, border: _bd);
Widget _ib(String tip, IconData i, VoidCallback f, [Color? c, Key? k]) =>
    IconButton(key: k, tooltip: tip, onPressed: f, icon: exIc(i, 20, c));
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
        final row = exRowC([
          Text('Itinerary', style: _T.display(size: 18)),
          if (n > 0) BayHopChip(label: n == 1 ? '1 stop' : '$n stops'),
          if (n > 0) BayHopChip(label: j.formatDurationCompact(mins)),
          const Spacer(),
          if (n > 0) TextButton(onPressed: clear, child: const Text('Clear')),
        ], 8);
        final hCol = Column(children: [const BayHopSheetHandle(), row]);
        final hdr = exPadE(const .fromLTRB(16, 8, 8, 4), hCol);
        final emptySt = exSt(14, _C.muted, .w500, 1.35);
        final list = n == 0
            ? exPad(Text(_emptyMsg, style: emptySt), 18)
            : ReorderableListView.builder(
                scrollController: sc,
                buildDefaultDragHandles: false,
                padding: const .fromLTRB(12, 4, 12, 8),
                itemCount: n,
                onReorderItem: controller.reorder,
                itemBuilder: (c, i) => _tile(c, stops[i], i),
              );
        const rk = ValueKey('itinerary-route-trip');
        const ri = Icon(Icons.alt_route_rounded);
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
    const di = Icons.directions_rounded;
    final dk = ValueKey('itinerary-directions-${s.localId}');
    final dBtn = d == null ? null : _ib('Directions', di, d, _C.aiBlue, dk);
    final rBtn = _ib('Remove', Icons.close_rounded, () => _remove(ctx, s));
    final gi = exIc(Icons.drag_indicator_rounded, 20, _C.faint);
    final grip = exPadE(exHv(8, 10), gi);
    final p = _pin(i + 1, hollow: onTap == null);
    final info = exE(exCol(lines, 2));
    final drag = ReorderableDragStartListener(index: i, child: grip);
    final ch = [p, const SizedBox(width: 12), info, ?dBtn, rBtn, drag];
    final body = exPadE(const .fromLTRB(12, 10, 4, 10), Row(children: ch));
    final tap = InkWell(borderRadius: _r15, onTap: onTap, child: body);
    final m = Material(color: Colors.transparent, child: tap);
    final sk = ValueKey('itinerary-stop-${s.localId}');
    const mg = EdgeInsets.only(bottom: 8);
    return Container(key: sk, margin: mg, decoration: _dec, child: m);
  }

  Widget _pin(int n, {required bool hollow}) {
    final fg = hollow ? _C.muted : _w;
    final st = _T.mono(size: 12.5, weight: .w800, color: fg);
    final dec = BoxDecoration(
      color: hollow ? Colors.transparent : _C.aiPurple,
      shape: .circle,
      border: .all(color: hollow ? _C.faintLine : _w, width: 2),
      boxShadow: hollow ? null : _pinSh,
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
