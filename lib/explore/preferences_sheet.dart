import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:flutter/material.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _T = BayHopText;
typedef _SL = List<String>;
typedef _Fn<T> = ValueChanged<T?>;
Future<void> showExplorePreferencesSheet(
  BuildContext context, {
  required ExplorePreferencesController controller,
  GameProgressController? gameProgress,
}) => showBayHopModalSheet(
  context,
  ExplorePreferencesSheet(controller: controller, gameProgress: gameProgress),
);

class ExplorePreferencesSheet extends StatelessWidget {
  const ExplorePreferencesSheet({
    required this.controller,
    this.gameProgress,
    super.key,
  });
  final ExplorePreferencesController controller;
  final GameProgressController? gameProgress;
  static final List<_SL> _l =
      '''
food,coffee,art,museums,architecture,outdoors,views,music,nightlife,shopping,history,family|step-free,elevator access,low-sensory,stroller-friendly|1h,2h,3h,half day,full day|cozy,adventurous,romantic,playful,chill,curious'''
          .split('|')
          .map((s) => s.split(','))
          .toList();
  static const Map<ExploreUserMode, String> _modes = {
    .local: 'Here now',
    .visiting: 'Visiting',
    .planning: 'Planning',
    .browsing: 'Just browsing',
  };
  @override
  Widget build(BuildContext context) => BayHopModalSheetFrame(
    scaffoldKey: const ValueKey('explore-preferences-sheet'),
    initialChildSize: 0.75,
    builder: (_, sc) => ValueListenableBuilder(
      valueListenable: controller,
      builder: (_, p, _) => _content(p, sc),
    ),
  );
  Widget _content(ExplorePreferences p, ScrollController sc) {
    void u(ExplorePreferences n) => controller.value = n;
    final cp = p.copyWith;
    final segs = [
      for (final b in ExploreBudget.values)
        ButtonSegment(value: b, label: Text(b.label)),
    ];
    final budget = SegmentedButton(
      segments: segs,
      selected: {p.budget},
      onSelectionChanged: (s) => u(cp(budget: s.first)),
    );
    const sub = 'Optional filters to tailor your Explore picks.';
    final hCol = exCol([
      const BayHopSheetHandle(),
      Text('Explore preferences', style: _T.display(size: 19)),
      Text(sub, style: _T.muted),
    ], 4);
    final head = exPadE(const .fromLTRB(16, 8, 16, 8), hCol);
    final acc = p.accessibilityNeeds;
    final dt = p.durationTarget;
    final um = p.userModeOverride;
    const wk = ExploreWalking.values;
    const umFoot = 'Cleared = detected from your location.';
    void setUm(ExploreUserMode? v) => u(cp(userModeOverride: v));
    final items = <Widget>[
      _m('INTERESTS', _l[0], p.interests, (v) => u(cp(interests: v))),
      _sec('BUDGET', budget),
      _s('WALKING', wk, p.walking, (v) => u(cp(walking: v)), (w) => w.name),
      _m('ACCESSIBILITY', _l[1], acc, (v) => u(cp(accessibilityNeeds: v))),
      _s('TRIP LENGTH', _l[2], dt, (v) => u(cp(durationTarget: v))),
      _s('MOOD', _l[3], p.mood, (v) => u(cp(mood: v))),
      _s('I AM…', _modes.keys, um, setUm, (m) => _modes[m]!, umFoot),
      if (gameProgress case final gp?) _badges(gp),
    ];
    void rst() => u(const ExplorePreferences());
    final btn = TextButton(onPressed: rst, child: const Text('Reset all'));
    final al = Align(alignment: .centerRight, child: btn);
    const pad = EdgeInsets.fromLTRB(16, 6, 16, 10);
    final reset = SafeArea(top: false, minimum: pad, child: al);
    final list = ListView(controller: sc, padding: pad, children: items);
    return exColS([
      head,
      const Divider(height: 1, thickness: 1, color: BayHopColors.hairline),
      exE(list),
      const Divider(height: 1, thickness: 1, color: BayHopColors.hairline),
      reset,
    ]);
  }

  Widget _badges(GameProgressController gp) => ValueListenableBuilder(
    valueListenable: gp,
    builder: (_, st, _) {
      if (st.badges.isEmpty) return const SizedBox.shrink();
      final ic = exIc(PhosphorIconsFill.trophy, 15, BayHopColors.accent);
      final cs = [
        for (final b in st.badges)
          Chip(avatar: ic, label: Text(b.label), visualDensity: .compact),
      ];
      return _sec('BADGES EARNED', exWrap(cs, 8));
    },
  );
  Widget _sec(String l, Widget c) =>
      exPadE(const .only(bottom: 20), exCol([Text(l, style: _T.label), c], 8));
  Widget _m(String l, _SL opts, _SL sel, ValueChanged<_SL> cb) => _sec(
    l,
    exWrap([
      for (final o in opts)
        FilterChip(
          label: Text(o),
          selected: sel.contains(o),
          onSelected: (on) =>
              cb(on ? [...sel, o] : sel.where((x) => x != o).toList()),
        ),
    ], 8),
  );
  Widget _s<T>(
    String l,
    Iterable<T> opts,
    T? cur,
    _Fn<T> cb, [
    String Function(T)? f,
    String? ft,
  ]) {
    Widget ch(T o) => ChoiceChip(
      label: Text(f != null ? f(o) : '$o'),
      selected: cur == o,
      onSelected: (on) => cb(on ? o : null),
    );
    final cs = exWrap([for (final o in opts) ch(o)], 8);
    return _sec(l, ft == null ? cs : exCol([cs, Text(ft, style: _T.muted)], 6));
  }
}
