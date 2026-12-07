import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/shell/generation_progress.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/shell/genui_plain_answer_card.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
typedef _S = ExploreStarterSuggestion;

const List<ExploreStarterSuggestion> exploreStarterSuggestions = [
  _S(
    title: 'Half-day neighborhood loop by transit',
    subtitle: '2–3 stops along one line',
  ),
  _S(
    title: 'Rainy-day indoor route',
    subtitle: 'Bookshops, cafes, and galleries',
    icon: PhosphorIconsRegular.cloudRain,
  ),
  _S(
    title: 'Food crawl along a single line',
    subtitle: 'Easy hops between great bites',
    icon: PhosphorIconsRegular.forkKnife,
  ),
  _S(
    title: 'Play a transit city challenge',
    subtitle: 'Checkpoints, bingo, or mystery stop',
    icon: PhosphorIconsRegular.ticket,
  ),
];

class ExploreStarterSuggestion {
  const ExploreStarterSuggestion({
    required this.title,
    this.subtitle = '',
    this.icon = PhosphorIconsRegular.compass,
  });
  final String title;
  final String subtitle;
  final IconData icon;
}

class ExploreSheetContent extends StatelessWidget {
  const ExploreSheetContent({
    required this.controller,
    required this.onSend,
    this.onViewItinerary,
    this.onStartNavigation,
    this.gameProgress,
    this.cityListenable,
    this.onEditCity,
    this.onEditPreferences,
    super.key,
  });
  final ExploreModeController controller;
  final ValueChanged<String> onSend;
  final VoidCallback? onViewItinerary;
  final void Function(List<ItineraryStop> stops)? onStartNavigation;
  final GameProgressController? gameProgress;
  final ValueListenable<SelectedCity?>? cityListenable;
  final VoidCallback? onEditCity;
  final VoidCallback? onEditPreferences;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = BayHopResponsive.sidePaddingFor(context);
    final bot = BayHopResponsive.resultAreaBottomPaddingFor(context);
    final del = ExploreActionDelegate(
      c.itineraryController,
      onViewItinerary: onViewItinerary,
      onStartNavigation: onStartNavigation,
      gameProgress: gameProgress,
    );
    Widget content(BuildContext _, BoxConstraints bc) {
      final w = bc.maxWidth;
      final mw = w < 760 ? 680.0 : (w < 1100 ? w - 32 : 1120.0);
      final (b, ch) = (BoxConstraints(maxWidth: mw), _body(c.state.value, del));
      final box = ConstrainedBox(constraints: b, child: ch);
      return Center(child: box);
    }

    final p1 = EdgeInsets.fromLTRB(s, 4, s, 8);
    final p2 = EdgeInsets.fromLTRB(s, 4, s, bot);
    return ListenableBuilder(
      listenable: Listenable.merge([c, c.state, ?cityListenable]),
      builder: (_, _) => exColS([
        exPadE(p1, _navBar()),
        exPadE(p2, LayoutBuilder(builder: content)),
      ]),
    );
  }

  Widget _navBar() {
    final city = cityListenable?.value?.name ?? 'Choose city';
    final lead = <Widget>[
      if (controller.canGoBack)
        IconButton(
          tooltip: 'Back',
          onPressed: controller.goBack,
          style: IconButton.styleFrom(
            backgroundColor: _C.surface,
            foregroundColor: _C.ink,
            side: const BorderSide(color: _C.hairline),
          ),
          visualDensity: .compact,
          icon: const Icon(PhosphorIconsRegular.arrowLeft, size: 17),
        ),
      if (onEditCity != null)
        ActionChip(
          key: const ValueKey('explore-city-pill'),
          avatar: exIc(PhosphorIconsRegular.mapPin, 15, _C.teal),
          label: Text(city),
          labelStyle: exSt(13, _C.teal, .w700),
          side: const BorderSide(color: Color(0x330E5E63)),
          backgroundColor: _C.tealSoft,
          visualDensity: .compact,
          onPressed: onEditCity,
        ),
      if (onEditPreferences != null)
        IconButton(
          key: const ValueKey('explore-tune-button'),
          tooltip: 'Preferences',
          onPressed: onEditPreferences,
          style: IconButton.styleFrom(
            backgroundColor: _C.surface,
            foregroundColor: _C.ink,
            side: const BorderSide(color: _C.hairline),
          ),
          visualDensity: .compact,
          icon: exIc(PhosphorIconsRegular.slidersHorizontal, 17, _C.ink),
        ),
    ];
    return exStrip(40, 9 + lead.length, (_, i) {
      if (i < lead.length) return lead[i];
      final k = i - lead.length + 9;
      final (l, p) = _chips[k];
      return exChip(l, () => onSend(p), ic: _icons[k]);
    });
  }

  Widget _body(GenUiSessionState st, ActionDelegate del) {
    final r = controller.session.retryLast;
    if (st.isWaiting) {
      final lr = controller.session.liveResponse;
      if (st.isStreamingSurface && st.surfaces.isNotEmpty) {
        final liveCtx = controller.session.contextFor(st.surfaces.last);
        return exColS([
          Surface(surfaceContext: liveCtx, actionDelegate: del),
          StreamingSurfaceBanner(
            liveResponse: lr,
            statusMessage: st.statusMessage,
          ),
        ], 10);
      }
      const b = BayHopSkeletonBar(width: .infinity, height: 64, radius: 12);
      const t = BayHopSkeletonBar(width: 170, height: 15);
      const g = SizedBox(height: 6);
      final sk = bayHopCard(child: exCol(const [t, g, b, b], 10));
      return GenerationProgress(
        liveResponse: lr,
        explore: true,
        statusMessage: st.statusMessage,
        child: sk,
      );
    }
    final res = _result(st, del);
    if (st.error case final e?) {
      final c = GenUiErrorCard(error: e, latestText: st.latestText, onRetry: r);
      return exColS([c, ?res], 12);
    }
    if (st.latestText.trim().isNotEmpty && controller.showPlainText) {
      return GenUiPlainAnswerCard(text: st.latestText, onShowAsCards: r);
    }
    if (res != null) {
      final dg = GenUiDegradedBanner(onRegenerate: r);
      return st.isDegraded ? exColS([dg, res], 12) : res;
    }
    return exCol([
      Padding(
        padding: const EdgeInsets.only(left: 2),
        child: Text('EXPLORE IDEAS', style: _T.label),
      ),
      bayHopGroupedList(
        children: [
          for (final item in exploreStarterSuggestions)
            exTap(
              exPadE(
                exHv(14, 13),
                exRowC([
                  exIc(item.icon, 19, _C.ink),
                  exE(
                    exCol([
                      exTxt(item.title, exSt(14.5, _C.ink, .w600)),
                      if (item.subtitle.isNotEmpty)
                        exTxt(item.subtitle, _T.muted),
                    ], 1),
                  ),
                  exIc(PhosphorIconsRegular.caretRight, 15, _C.faint),
                ], 12),
              ),
              () => onSend(item.title),
              12,
            ),
        ],
      ),
    ], 8);
  }

  Widget? _result(GenUiSessionState st, ActionDelegate del) {
    final (s, ss) = (controller.selectedSnapshot, st.surfaces);
    final ctx =
        s?.surfaceContext ??
        (ss.isEmpty ? null : controller.session.contextFor(ss.last));
    if (ctx == null) return null;
    final req = s?.request ?? controller.latestRequest;
    final norm = req.trim().replaceAll(RegExp(r'\s+'), ' ');
    const base = 'the current Explore result';
    final subj = norm.isEmpty ? base : '$base/request "$norm"';
    const tail = '''
Keep it transit-friendly for the selected city, preserve what still works from the current result, and render a fresh Explore answer.''';
    final rx = exStrip(36, 5, (_, i) {
      final (l, ins) = _chips[i];
      void f() => onSend('Remix $subj. $ins $tail');
      return exChip(l, f, ic: _icons[i]);
    });
    return exColS([Surface(surfaceContext: ctx, actionDelegate: del), rx], 12);
  }
}

final List<(String, String)> _chips = [
  for (final l
      in '''
More like this|Generate more experiences with the same vibe but new places.
Cheaper|Make it cheaper with free or low-cost stops and fewer paid tickets.
Less walking|Reduce the walking and favor short hops, close clusters, and easy transit connections.
No transfers|Rework it to avoid transfers; prefer single-line or single-vehicle routes.
Indoor|Make it indoor-friendly so bad weather does not spoil it.
Add food|Add a fitting food or snack stop without derailing the plan.
More scenic|Make it more scenic with views, waterfronts, overlooks, parks, or memorable visual moments.
Adventurous|Make it more adventurous with a bolder, less obvious plan.
Safer at night|Optimize for late-night safety: well-lit busy stops, reliable late service, and an easy return route.
For You|Show personalized exploration ideas for my selected city.
One Shot|Build a one shot transit-friendly adventure in my selected city. Preview every stop before adding anything to my itinerary.
Games|Create a transit game for my city: bingo, mystery station, line crawl, or a passport challenge.
Nearby|Find nearby mini adventures and grounded places.
Food|Explore food stops, snack crawls, and coffee by transit.
Views|Find scenic views and transit-friendly lookout stops.
Culture|Explore museums, murals, music, bookstores, and culture stops.
Outdoors|Explore parks, waterfronts, walks, and outdoor stops.
Saved Stops|Suggest branches that complement my saved itinerary stops.'''
          .split('\n'))
    (l.split('|')[0], l.split('|')[1]),
];
const List<IconData> _icons = [
  PhosphorIconsRegular.arrowsClockwise,
  PhosphorIconsRegular.currencyDollar,
  PhosphorIconsRegular.personSimpleWalk,
  PhosphorIconsRegular.arrowsLeftRight,
  PhosphorIconsRegular.cloudRain,
  PhosphorIconsRegular.forkKnife,
  PhosphorIconsRegular.mountains,
  PhosphorIconsRegular.compass,
  PhosphorIconsRegular.moon,
  PhosphorIconsRegular.compass,
  PhosphorIconsRegular.lightning,
  PhosphorIconsRegular.ticket,
  PhosphorIconsRegular.mapPin,
  PhosphorIconsRegular.forkKnife,
  PhosphorIconsRegular.mountains,
  PhosphorIconsRegular.bank,
  PhosphorIconsRegular.tree,
  PhosphorIconsRegular.bookmarkSimple,
];

class ExploreActionDelegate implements ActionDelegate {
  const ExploreActionDelegate(
    this.itinerary, {
    this.onViewItinerary,
    this.onStartNavigation,
    this.gameProgress,
  });
  final ItineraryController itinerary;
  final VoidCallback? onViewItinerary;
  final void Function(List<ItineraryStop> stops)? onStartNavigation;
  final GameProgressController? gameProgress;
  @override
  bool handleEvent(
    BuildContext context,
    UiEvent event,
    SurfaceContext genUiContext,
    Widget Function(SurfaceDefinition, Catalog, String, DataContext)
    buildWidget,
  ) {
    if (event is! UserActionEvent) return false;
    final d = event.context;
    void sk(String m, {bool v = false}) => _snack(context, m, v: v);
    switch (event.name) {
      case 'add_itinerary_stop' || 'save_experience':
        final ok = itinerary.addFromAction(_ctx(d));
        sk(ok ? 'Added to itinerary' : 'Already in itinerary', v: ok);
      case 'add_itinerary_stops':
        final r = itinerary.addFromActions(_ctxs(d['stops']));
        sk(_bulkMsg(r), v: r.added > 0);
      case 'apply_itinerary_edits':
        final ops = itineraryEditOperationsFromJson(d['operations']);
        final r = applyItineraryEditOperations(itinerary.value, ops);
        if (r.appliedCount > 0) itinerary.replaceAll(r.stops);
        sk('Applied ${r.appliedCount} of ${r.totalCount} changes');
      case 'share':
        unawaited(Clipboard.setData(ClipboardData(text: _shareText(d))));
        sk('Copied to clipboard');
      case 'start_navigation':
        final s = _navStops(d);
        s.isEmpty
            ? sk('Nothing to navigate to yet')
            : onStartNavigation?.call(s);
      case 'game_start':
        final g = _game(d, ExploreContextScope.maybeOf(context)?.city?.name);
        if (g != null && gameProgress != null) {
          gameProgress!.startGame(g);
          sk('Game on! Check off stops as you go.');
        }
      case 'game_check':
        final (gp, t) = (gameProgress, j.nullableString(d['title']));
        final gt = j.nullableString(d['gameType']);
        final a = gp?.value.active;
        if (gp == null ||
            a == null ||
            a.title != t ||
            (gt != null && a.gameType != gt)) {
          sk('Tap Start game first');
          return true;
        }
        final lb = j.nullableString(d['label']);
        final f = a.checkpoints.indexWhere((c) => c.label == lb);
        final idx = f != -1 ? f : j.strictNullableInteger(d['index']);
        final b = idx == null ? null : gp.toggleCheckpoint(idx);
        if (b != null) sk('Badge earned: ${b.label}');
      default:
        return false;
    }
    return true;
  }

  List<ItineraryStop> _navStops(JsonMap d) {
    ItineraryStop st(JsonMap m, int i) =>
        ItineraryStop.fromAction(m, localId: 'nav-$i');
    if (d['stops'] is List) {
      return _ctxs(d['stops']).indexed.map((e) => st(e.$2, e.$1)).toList();
    }
    final dl = j.nullableString(d['destinationLabel']);
    final s = st({..._ctx(d), 'title': ?dl}, 0);
    return s.title == 'Stop' && s.latitude == null ? const [] : [s];
  }

  ActiveGameProgress? _game(JsonMap d, String? city) {
    final t = j.nullableString(d['title']);
    final gt = j.nullableString(d['gameType']);
    final raw = j.strictMapList(d['checkpoints']);
    if (t == null || gt == null || raw.isEmpty) return null;
    GameCheckpoint cp(JsonMap m) => GameCheckpoint(
      label: '${m['label'] ?? 'Checkpoint'}',
      hint: m['hint']?.toString(),
    );
    return ActiveGameProgress(
      gameType: gt,
      title: t,
      city: city,
      reward: j.nullableString(d['reward']),
      checkpoints: [for (final m in raw) cp(m)],
    );
  }

  String _shareText(JsonMap d) {
    const k = 'title,theme,description,story,whyRecommended,placeQuery';
    final ps = [for (final s in k.split(',')) ?j.nullableString(d[s])];
    const ft = 'Found with BayHop Explore';
    return ps.isEmpty ? ft : '${ps.join('\n')}\n— found with BayHop Explore';
  }

  JsonMap _ctx(JsonMap d) => d['place'] is Map ? j.map(d['place']) : d;
  List<JsonMap> _ctxs(Object? v) => j.strictMapList(v).map(_ctx).toList();
  String _bulkMsg(ItineraryAddResult r) {
    final (a, s) = (r.added, r.skipped);
    if (a == 0) return 'All stops already in itinerary';
    final m = 'Added $a stop${a == 1 ? '' : 's'}';
    return s == 0 ? m : '$m, skipped $s duplicate${s == 1 ? '' : 's'}';
  }

  void _snack(BuildContext ctx, String msg, {bool v = false}) {
    final ov = onViewItinerary;
    final act = v && ov != null
        ? SnackBarAction(label: 'View', onPressed: ov)
        : null;
    final sb = SnackBar(content: Text(msg), action: act);
    ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(sb);
  }
}
