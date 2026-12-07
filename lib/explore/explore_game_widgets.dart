import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/game_progress_scope.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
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

class GameTriviaQuestion {
  const GameTriviaQuestion({
    required this.question,
    required this.choices,
    required this.correctIndex,
    this.explanation,
  });
  factory GameTriviaQuestion.fromJson(JsonMap m) {
    final choices = j.stringList(m['choices']).take(4).toList();
    final idx = j.integer(m['correctIndex']);
    return GameTriviaQuestion(
      question: j.string(m['question'], 'Trivia question'),
      choices: choices,
      correctIndex: choices.isEmpty ? 0 : idx.clamp(0, choices.length - 1),
      explanation: j.nullableString(m['explanation']),
    );
  }
  final String question;
  final List<String> choices;
  final int correctIndex;
  final String? explanation;
}

class InteractiveGameCard extends StatefulWidget {
  const InteractiveGameCard({
    required this.gameType,
    required this.title,
    required this.checkpoints,
    required this.onAction,
    this.description,
    this.rules = const [],
    this.questions = const [],
    this.clues = const [],
    this.answer,
    this.reward,
    this.estDurationLabel,
    super.key,
  });
  factory InteractiveGameCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    final raw = j.mapList(m['checkpoints']).take(9);
    final rawQ = j.mapList(m['questions']).take(5);
    return InteractiveGameCard(
      gameType: j.string(m['gameType'], 'transit_bingo'),
      title: j.string(m['title'], 'Game'),
      description: j.nullableString(m['description']),
      rules: j.stringList(m['rules']).take(5).toList(),
      checkpoints: [for (final x in raw) GameCheckpointDraft.fromJson(x)],
      questions: [for (final q in rawQ) GameTriviaQuestion.fromJson(q)],
      clues: j.stringList(m['clues']).take(5).toList(),
      answer: j.nullableString(m['answer']),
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
  final List<GameTriviaQuestion> questions;
  final List<String> clues;
  final String? answer;
  final String? reward;
  final String? estDurationLabel;
  final void Function(String actionName, JsonMap context) onAction;

  @override
  State<InteractiveGameCard> createState() => _InteractiveGameCardState();
}

class _InteractiveGameCardState extends State<InteractiveGameCard> {
  final Set<int> _localChecked = {};
  final Map<int, int> _triviaAnswers = {};
  int _revealedClues = 1;
  bool _answerRevealed = false;

  @override
  void didUpdateWidget(covariant InteractiveGameCard old) {
    super.didUpdateWidget(old);
    if (old.title != widget.title || old.gameType != widget.gameType) {
      _localChecked.clear();
      _triviaAnswers.clear();
      _revealedClues = 1;
      _answerRevealed = false;
    }
  }

  bool _hasBingoLine(int size, bool Function(int) isMarked) {
    if (size < 2) return false;
    for (var r = 0; r < size; r++) {
      if (List.generate(size, (c) => r * size + c).every(isMarked)) return true;
    }
    for (var c = 0; c < size; c++) {
      if (List.generate(size, (r) => r * size + c).every(isMarked)) return true;
    }
    if (List.generate(size, (i) => i * size + i).every(isMarked)) return true;
    if (List.generate(size, (i) => i * size + (size - 1 - i)).every(isMarked)) {
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final act = GameProgressScope.maybeOf(context)?.value.active;
    final on =
        act != null && act.title == w.title && act.gameType == w.gameType;
    final fb = j.typeLabel(w.gameType);
    final (tL, tI) =
        _types[w.gameType] ??
        (fb.isEmpty ? 'Game' : fb, Icons.sports_esports_rounded);
    final hSt = exSt(11, _w, .w700).copyWith(letterSpacing: 0.6);
    final d = w.estDurationLabel;
    final dur = d == null ? null : exWpill(d, 11, p: exHv(10, 5), b: _w30);
    final hRow = exRowC([exIc(tI, 20, _w), exE(Text(tL, style: hSt)), ?dur], 8);
    const dec = BoxDecoration(gradient: _C.aiGradient);
    final hdr = DecoratedBox(decoration: dec, child: exPad(hRow));
    void start() => w.onAction('game_start', {
      'gameType': w.gameType,
      'title': w.title,
      'reward': ?w.reward,
      'estDurationLabel': ?d,
      'checkpoints': [
        for (final c in w.checkpoints) {'label': c.label, 'hint': ?c.hint},
      ],
    });

    bool doneAt(int i) => on
        ? (i < act.checkpoints.length && act.checkpoints[i].done)
        : _localChecked.contains(i);

    final isBingo =
        w.gameType == 'transit_bingo' &&
        (w.checkpoints.length == 9 || w.checkpoints.length == 4);
    final isTrivia = w.gameType == 'trivia' && w.questions.isNotEmpty;
    final isMystery =
        (w.gameType == 'mystery_station' || w.gameType == 'route_roulette') &&
        w.clues.isNotEmpty;

    const bdg = ExplorePill(label: 'Badge earned!', bg: _gBg, fg: _C.good);
    final cnt = on
        ? '${act.completedCount}/${act.checkpoints.length} checkpoints'
        : '';
    final foot = !on
        ? exBtn('Start game', Icons.play_arrow_rounded, start)
        : exRowC([Text(cnt, style: _T.monoBold), if (act.isComplete) bdg], 10);
    final rSt = exSt(12.5, _C.ink2, .w600);
    final rwIc = exIc(Icons.emoji_events_rounded, 16, _C.aiPurple);
    final rw = w.reward == null
        ? null
        : exRow([rwIc, exE(Text('Reward: ${w.reward}', style: rSt))], 6);

    final bodyWidget = isBingo
        ? _buildBingoGrid(on, doneAt)
        : isTrivia
        ? _buildTrivia()
        : isMystery
        ? _buildClueRevealer()
        : exCol([
            for (var i = 0; i < w.checkpoints.length; i++)
              _cp(w.checkpoints[i], i, doneAt(i)),
          ]);

    final col = exCol([
      Text(w.title, style: _T.display(size: 18)),
      if (w.description != null) Text(w.description!, style: _T.ink2),
      if (w.rules.isNotEmpty)
        exCol([for (final r in w.rules) Text('• $r', style: _T.ink2)], 4),
      ?rw,
      bodyWidget,
      if (!isTrivia) foot,
      if (w.gameType == 'route_roulette')
        exBtn(
          'Spin another route',
          Icons.casino_rounded,
          () => w.onAction('regenerate', {
            'label': 'Spin again',
            'instruction':
                'Generate a brand-new Route Roulette challenge in this city '
                'using a different transit line and fresh clues.',
          }),
          2,
        ),
    ], 10);
    return exCard0(exColS([hdr, exPad(col, 16)]));
  }

  Widget _buildBingoGrid(bool gameActive, bool Function(int) doneAt) {
    final cps = widget.checkpoints;
    final size = cps.length == 9 ? 3 : 2;
    final bingo = _hasBingoLine(size, doneAt);
    Widget cell(int i) {
      final marked = doneAt(i);
      final bg = marked ? _C.aiPurple.withValues(alpha: 0.16) : _C.chipBg;
      final bd = marked ? _C.aiPurple : _C.hairline;
      final txtStyle = exSt(
        11.5,
        marked ? _C.aiPurple : _C.ink,
        marked ? .w700 : .w600,
        1.2,
      );
      return exTap(
        exBox(
          Center(
            child: Column(
              mainAxisSize: .min,
              spacing: 4,
              children: [
                Icon(
                  marked ? Icons.check_circle_rounded : Icons.grid_view_rounded,
                  size: 16,
                  color: marked ? _C.aiPurple : _C.faint,
                ),
                Text(
                  cps[i].label,
                  textAlign: .center,
                  maxLines: 3,
                  overflow: .ellipsis,
                  style: txtStyle,
                ),
              ],
            ),
          ),
          bg,
          12,
          p: const .all(8),
          b: bd,
        ),
        () {
          if (gameActive) {
            widget.onAction('game_check', {
              'index': i,
              'label': cps[i].label,
              'title': widget.title,
              'gameType': widget.gameType,
            });
          } else {
            setState(() {
              if (!_localChecked.remove(i)) _localChecked.add(i);
            });
          }
        },
        12,
      );
    }

    return exColS([
      if (bingo)
        const ExplorePill(
          label: 'BINGO! You completed a line!',
          bg: _gBg,
          fg: _C.good,
          icon: Icons.celebration_rounded,
        ),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: size * size,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: size,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: size == 3 ? 1.0 : 1.5,
        ),
        itemBuilder: (_, i) => cell(i),
      ),
    ], 8);
  }

  Widget _buildTrivia() {
    final qs = widget.questions;
    final answered = _triviaAnswers.length;
    var correct = 0;
    for (final e in _triviaAnswers.entries) {
      if (e.key < qs.length && e.value == qs[e.key].correctIndex) correct++;
    }
    return exColS([
      exRowC([
        Text(
          'Score: $correct / ${qs.length}',
          style: _T.mono(size: 12.5, weight: .w700, color: _C.aiPurple),
        ),
        const Spacer(),
        if (answered == qs.length)
          const ExplorePill(label: 'Quiz complete!', bg: _gBg, fg: _C.good),
      ]),
      for (final (qi, q) in qs.indexed) _triviaCard(qi, q),
    ], 10);
  }

  Widget _triviaCard(int qi, GameTriviaQuestion q) {
    final picked = _triviaAnswers[qi];
    final locked = picked != null;
    Widget choiceBtn(int ci, String label) {
      final isRight = ci == q.correctIndex;
      final isPicked = ci == picked;
      final bg = !locked
          ? _C.chipBg
          : isRight
          ? _gBg
          : isPicked
          ? _C.severe.withValues(alpha: 0.14)
          : _C.chipBg;
      final fg = !locked
          ? _C.ink
          : isRight
          ? _C.good
          : isPicked
          ? _C.severeText
          : _C.muted;
      return exTap(
        exBox(
          exRowC([
            Icon(
              !locked
                  ? Icons.radio_button_unchecked_rounded
                  : isRight
                  ? Icons.check_circle_rounded
                  : isPicked
                  ? Icons.cancel_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: fg,
            ),
            exE(Text(label, style: exSt(13, fg, .w600, 1.25))),
          ], 8),
          bg,
          10,
          p: exHv(10, 8),
        ),
        locked ? () {} : () => setState(() => _triviaAnswers[qi] = ci),
        10,
      );
    }

    return exBox(
      exColS([
        Text('${qi + 1}. ${q.question}', style: _T.bold),
        for (final (ci, ch) in q.choices.indexed) choiceBtn(ci, ch),
        if (locked && q.explanation != null)
          Text(q.explanation!, style: _T.muted),
      ], 7),
      const Color(0x0D76808A),
      14,
      p: const .all(12),
    );
  }

  Widget _buildClueRevealer() {
    final clues = widget.clues;
    final visible = _revealedClues.clamp(1, clues.length);
    return exColS([
      for (var i = 0; i < visible; i++)
        exBox(
          exRow([
            ExplorePill(
              label: 'Clue ${i + 1}',
              bg: _C.aiPurple.withValues(alpha: 0.14),
              fg: _C.aiPurple,
              fontSize: 10.5,
            ),
            exE(Text(clues[i], style: _T.ink2)),
          ], 8),
          _C.chipBg,
          12,
          p: const .all(10),
        ),
      if (visible < clues.length)
        exBtn(
          'Reveal clue ${visible + 1}',
          Icons.visibility_rounded,
          () => setState(() => _revealedClues = visible + 1),
          1,
        )
      else if (widget.answer != null && !_answerRevealed)
        exBtn(
          'Reveal answer',
          Icons.lightbulb_rounded,
          () => setState(() => _answerRevealed = true),
          1,
        ),
      if (_answerRevealed && widget.answer != null)
        bayHopNoteBanner('Answer: ${widget.answer!}', padding: const .all(10)),
      if (widget.checkpoints.isNotEmpty)
        exCol([
          for (var i = 0; i < widget.checkpoints.length; i++)
            _cp(widget.checkpoints[i], i, _localChecked.contains(i)),
        ]),
    ], 8);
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
    final d = {
      'index': i,
      'label': l,
      'title': widget.title,
      'gameType': widget.gameType,
    };
    return exTap(row, () => widget.onAction('game_check', d), 10);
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
