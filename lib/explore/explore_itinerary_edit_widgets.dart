import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;

class ItineraryEditProposal extends StatelessWidget {
  const ItineraryEditProposal({
    required this.summary,
    required this.operations,
    required this.onAction,
    super.key,
  });
  factory ItineraryEditProposal.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return ItineraryEditProposal(
      summary: j.string(m['summary'], 'Suggested changes to your itinerary.'),
      operations: List.unmodifiable(j.strictMapList(m['operations'])),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String summary;
  final List<JsonMap> operations;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) {
    final snap = ItineraryScope.maybeOf(context)?.value ?? const [];
    final ops = itineraryEditOperationsFromJson(operations);
    final res = applyItineraryEditOperations(snap, ops);
    final ttl = Text('Proposed itinerary update', style: _T.display(size: 17));
    final lead = Container(
      width: 32,
      height: 32,
      decoration: bayHopSquircleDecoration(
        color: _C.surfaceSubtle,
        radius: 9,
        borderColor: _C.hairline,
      ),
      child: exIc(PhosphorIconsRegular.arrowsLeftRight, 16, _C.ink),
    );
    final head = exRowC([lead, exE(ttl)], 10);
    const ic = Icon(
      PhosphorIconsRegular.arrowRight,
      size: 18,
      color: _C.muted,
    );
    void apply() =>
        onAction('apply_itinerary_edits', {'operations': operations});
    const stale = ExploreNoteCard(
      text: 'These suggestions no longer match your itinerary',
    );
    final diff = exRow([
      _col('BEFORE', snap, res.removedOrReplacedLocalIds, 1),
      const Padding(padding: .fromLTRB(8, 30, 8, 0), child: ic),
      _col('AFTER', res.stops, res.replacementLocalIds, 2),
    ]);
    final empty = snap.isEmpty || res.appliedCount == 0;
    final kids = [
      head,
      Text(summary, style: _T.ink2),
      if (empty) stale else diff,
      if (!empty) exBtn('Apply changes', PhosphorIconsBold.check, apply),
    ];
    return bayHopCard(child: exCol(kids, 12));
  }

  Widget _col(String l, List<ItineraryStop> s, Set<String> mk, int mode) => exE(
    exCol([
      Text(l, style: _T.label),
      if (s.isEmpty)
        Text('No stops', style: _T.muted)
      else
        for (var i = 0; i < s.length; i++)
          _row(i, s[i].title, mk.contains(s[i].localId) ? mode : 0),
    ], 5),
  );

  Widget _row(int i, String title, int mode) {
    final (struck, hl) = (mode == 1, mode == 2);
    final col = hl ? _C.good : (struck ? _C.muted : _C.ink2);
    final st = exSt(12.5, col, hl ? .w700 : .w600, 1.25).copyWith(
      decoration: struck ? .lineThrough : null,
      decorationColor: _C.muted,
    );
    final nSt = _T.mono(size: 10.5, color: hl ? _C.good : _C.faint);
    final t = exE(Text(title, style: st));
    final row = exRow([Text('${i + 1}', style: nSt), t], 6);
    final bg = hl ? const Color(0x161F7A4C) : _C.surfaceSubtle;
    final bd = hl ? const Color(0x331F7A4C) : _C.hairline;
    return exW(exBox(row, bg, 10, p: exHv(8, 6), b: bd));
  }
}
