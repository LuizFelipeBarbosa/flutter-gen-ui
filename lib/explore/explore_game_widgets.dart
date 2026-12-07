import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const Color _gBg = Color(0x242E9E5B);
const Color _w30 = Color(0x4DFFFFFF);

class GameCheckpointDraft {
  const GameCheckpointDraft({required this.label, this.hint, this.placeQuery});
  factory GameCheckpointDraft.fromJson(JsonMap m) => GameCheckpointDraft(
    label: j.string(m['label'], 'Checkpoint'),
    hint: j.nullableString(m['hint']),
    placeQuery: j.nullableString(m['placeQuery']),
  );
  final String label;
  final String? hint;
  final String? placeQuery;
}

class InteractiveGameCard extends StatelessWidget {
  const InteractiveGameCard({
    required this.gameType,
    required this.title,
    required this.checkpoints,
    required this.onAction,
    this.description,
    this.rules = const [],
    this.reward,
    this.estDurationLabel,
    super.key,
  });
  factory InteractiveGameCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final raw = j.mapList(m['checkpoints']).take(8);
    return InteractiveGameCard(
      gameType: j.string(m['gameType'], 'transit_bingo'),
      title: j.string(m['title'], 'Game'),
      description: j.nullableString(m['description']),
      rules: j.stringList(m['rules']).take(5).toList(),
      checkpoints: [for (final x in raw) GameCheckpointDraft.fromJson(x)],
      reward: j.nullableString(m['reward']),
      estDurationLabel: j.nullableString(m['estDurationLabel']),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String gameType;
  final String title;
  final String? description;
  final List<String> rules;
  final List<GameCheckpointDraft> checkpoints;
  final String? reward;
  final String? estDurationLabel;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) {
    final act = GameProgressScope.maybeOf(context)?.value.active;
    final on = act != null && act.title == title && act.gameType == gameType;
    final fb = j.typeLabel(gameType);
    final (tL, tI) =
        _types[gameType] ??
        (fb.isEmpty ? 'Game' : fb, Icons.sports_esports_rounded);
    final hSt = exSt(11, _w, .w700).copyWith(letterSpacing: 0.6);
    final d = estDurationLabel;
    final dur = d == null ? null : exWpill(d, 11, p: exHv(10, 5), b: _w30);
    final hRow = exRowC([exIc(tI, 20, _w), exE(Text(tL, style: hSt)), ?dur], 8);
    const dec = BoxDecoration(gradient: _C.aiGradient);
    final hdr = DecoratedBox(decoration: dec, child: exPad(hRow));
    void start() => onAction('game_start', {
      'gameType': gameType,
      'title': title,
      'reward': ?reward,
      'estDurationLabel': ?d,
      'checkpoints': [
        for (final c in checkpoints) {'label': c.label, 'hint': ?c.hint},
      ],
    });
    const bdg = ExplorePill(label: 'Badge earned!', bg: _gBg, fg: _C.good);
    final cnt = on
        ? '${act.completedCount}/${act.checkpoints.length} checkpoints'
        : '';
    final foot = !on
        ? exBtn('Start game', Icons.play_arrow_rounded, start)
        : exRowC([Text(cnt, style: _T.monoBold), if (act.isComplete) bdg], 10);
    final rSt = exSt(12.5, _C.ink2, .w600);
    final rwIc = exIc(Icons.emoji_events_rounded, 16, _C.aiPurple);
    final rw = reward == null
        ? null
        : exRow([rwIc, exE(Text('Reward: $reward', style: rSt))], 6);
    bool doneAt(int i) =>
        on && i < act.checkpoints.length && act.checkpoints[i].done;
    final n = checkpoints.length;
    final cps = [for (var i = 0; i < n; i++) _cp(checkpoints[i], i, doneAt(i))];
    final col = exCol([
      Text(title, style: _T.display(size: 18)),
      if (description != null) Text(description!, style: _T.ink2),
      if (rules.isNotEmpty)
        exCol([for (final r in rules) Text('• $r', style: _T.ink2)], 4),
      ?rw,
      exCol(cps),
      foot,
    ], 10);
    return exCard0(exColS([hdr, exPad(col, 16)]));
  }

  Widget _cp(GameCheckpointDraft cp, int i, bool done) {
    final base = exSt(14, done ? _C.muted : _C.ink, .w600);
    final st = done ? base.copyWith(decoration: .lineThrough) : base;
    final icD = done ? Icons.check_circle_rounded : Icons.circle_outlined;
    final ic = exIc(icD, 20, done ? _C.good : _C.muted);
    final h = cp.hint;
    final txt = exCol([
      Text(cp.label, style: st),
      if (h != null) Text(h, style: _T.faint),
    ], 2);
    final row = exPadE(exHv(0, 6), exRow([ic, exE(txt)], 10));
    final l = cp.label;
    final d = {'index': i, 'label': l, 'title': title, 'gameType': gameType};
    return exTap(row, () => onAction('game_check', d), 10);
  }
}

const Map<String, (String, IconData)> _types = {
  'transit_bingo': ('Transit Bingo', Icons.grid_on_rounded),
  'mystery_station': ('Mystery Station', Icons.help_center_rounded),
  'route_roulette': ('Route Roulette', Icons.casino_rounded),
  'neighborhood_quest': ('Neighborhood Quest', Icons.explore_rounded),
  'line_crawl': ('Line Crawl', Icons.linear_scale_rounded),
  'trivia': ('Transit Trivia', Icons.quiz_rounded),
  'passport_challenge': ('City Passport', Icons.card_membership_rounded),
};
