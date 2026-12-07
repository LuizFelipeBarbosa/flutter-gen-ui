import 'package:bayhop/explore/explore_context_scope.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
const Color _w = Colors.white;
const Color _bBg = Color(0x33FFFFFF);
const Color _bBd = Color(0x47FFFFFF);
const Color _cBg = Color(0x29FFFFFF);
const IconData _bmOn = Icons.bookmark_added_rounded;

class ExploreHeroCard extends StatelessWidget {
  const ExploreHeroCard({
    required this.city,
    required this.theme,
    this.greeting,
    this.contextLine,
    this.badges = const [],
    this.placeQuery,
    this.client,
    super.key,
  });
  factory ExploreHeroCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return ExploreHeroCard(
      city: j.string(m['city'], 'Your city'),
      theme: j.string(m['theme']),
      greeting: j.nullableString(m['greeting']),
      contextLine: j.nullableString(m['contextLine']),
      badges: j.stringList(m['badges']).take(4).toList(),
      placeQuery: j.nullableString(m['placeQuery']),
    );
  }
  final String city;
  final String theme;
  final String? greeting;
  final String? contextLine;
  final List<String> badges;
  final String? placeQuery;
  final GooglePlacesClient? client;
  @override
  Widget build(BuildContext context) => ExPlaceEnricher(
    placeQuery,
    (ctx, e) {
      final sc = ExploreContextScope.maybeOf(ctx);
      final (w, t) = (sc?.weather?.promptLabel, sc?.cityLocalTime);
      final line = w == null && t == null
          ? contextLine
          : [?w, if (t != null) j.formatLocalDayTime(t)].join(' · ');
      final pills = [
        for (final b in badges) exWpill(b, 11.5, bg: _bBg, b: _bBd),
      ];
      final cp = line == null
          ? null
          : exWpill(line, 11.5, bg: _cBg, ic: Icons.wb_sunny_rounded);
      final tSt = exSt(14, const Color(0xE6FFFFFF), .w500, 1.3);
      final gSt = exSt(13, const Color(0xCCFFFFFF));
      final col = exCol([
        if (badges.isNotEmpty) exWrap(pills),
        const Spacer(),
        if (greeting != null) Text(greeting!, style: gSt),
        exTxt(city, _T.display(size: 26, color: _w, height: 1.05), 2),
        if (theme.isNotEmpty) exTxt(theme, tSt, 2),
        if (cp != null) exPadE(const .only(top: 6), cp),
      ], 5);
      final u = e?.photoUri?.toString();
      final img = exImg(u, Icons.travel_explore_rounded, null, 240);
      final st = Stack(
        fit: .expand,
        children: [
          img,
          exScrim(const [0.06, 0.74]),
          exPad(col, 18),
        ],
      );
      return exClip(exW(st, 240), 18);
    },
    client: client,
    maxPx: const (1200, 720),
  );
}

class GeneratedExperienceCard extends StatelessWidget {
  const GeneratedExperienceCard({
    required this.title,
    required this.description,
    required this.query,
    required this.onAction,
    this.theme,
    this.whyRecommended,
    this.durationLabel,
    this.transitDifficulty,
    this.walkingLabel,
    this.budgetLabel,
    this.bestTime,
    this.confidence = 'estimated',
    this.placeQuery,
    this.actionName = 'open_experience',
    this.client,
    super.key,
  });
  factory GeneratedExperienceCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return GeneratedExperienceCard(
      title: j.string(m['title'], 'Experience'),
      description: j.string(m['description']),
      query: j.string(m['query']),
      theme: j.nullableString(m['theme']),
      whyRecommended: j.nullableString(m['whyRecommended']),
      durationLabel: j.nullableString(m['durationLabel']),
      transitDifficulty: j.nullableString(m['transitDifficulty']),
      walkingLabel: j.nullableString(m['walkingLabel']),
      budgetLabel: j.nullableString(m['budgetLabel']),
      bestTime: j.nullableString(m['bestTime']),
      confidence: j.string(m['confidence'], 'estimated'),
      placeQuery: j.nullableString(m['placeQuery']),
      actionName: j.string(m['actionName'], 'open_experience'),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String title;
  final String description;
  final String query;
  final String? theme;
  final String? whyRecommended;
  final String? durationLabel;
  final String? transitDifficulty;
  final String? walkingLabel;
  final String? budgetLabel;
  final String? bestTime;
  final String confidence;
  final String? placeQuery;
  final String actionName;
  final GooglePlacesClient? client;
  final void Function(String actionName, JsonMap context) onAction;
  Widget _btn(String tip, IconData ic, Color c, VoidCallback f) => IconButton(
    tooltip: tip,
    visualDensity: .compact,
    iconSize: 18,
    color: c,
    onPressed: f,
    icon: Icon(ic),
  );
  @override
  Widget build(BuildContext context) => ExPlaceEnricher(placeQuery, (ctx, e) {
    final pq = placeQuery?.trim();
    final hasPq = pq != null && pq.isNotEmpty;
    final b = budgetLabel != null && !isUnknownFact(budgetLabel!)
        ? budgetLabel
        : (e?.place.priceLabel ?? budgetLabel);
    final td = transitDifficulty;
    final tr = td == null ? null : j.capitalize(td.toLowerCase());
    Widget f(IconData i, String v) => ExploreFactRow(
      icon: i,
      value: v,
      expanded: false,
      iconSize: 13,
      textStyle: exSt(12, _C.ink2, .w600),
    );
    final facts = [
      if (durationLabel != null) f(Icons.schedule_rounded, durationLabel!),
      if (tr != null) f(Icons.tram_rounded, tr),
      if (walkingLabel != null) f(Icons.directions_walk_rounded, walkingLabel!),
      if (b != null) f(Icons.payments_rounded, b),
      if (bestTime != null) f(Icons.access_time_rounded, bestTime!),
    ];
    final data = <String, Object?>{
      'title': title,
      'query': query,
      'theme': ?theme,
      if (hasPq) 'placeQuery': pq,
      'whyRecommended': ?whyRecommended,
      if (e != null) 'place': e.place.toJson(),
    };
    final saved =
        ItineraryScope.maybeOf(ctx)?.containsActionContext(data) ?? false;
    final wSt = _T.ink2.copyWith(fontSize: 12.5, fontStyle: .italic);
    final cf = bayHopConfidenceFromJson(confidence);
    final bdg = BayHopConfidenceBadge(confidence: cf, pill: true);
    final ttl = exE(exTxt(title, _T.display(size: 17), 2));
    final sv = _btn(
      saved ? 'In itinerary' : 'Save to itinerary',
      saved ? _bmOn : Icons.bookmark_add_outlined,
      saved ? _C.aiPurple : _C.muted,
      () => onAction('save_experience', data),
    );
    void share() => onAction('share', {...data, 'description': description});
    final sh = _btn('Share', Icons.ios_share_rounded, _C.muted, share);
    final wIc = exIc(Icons.auto_awesome_rounded, 14, _C.aiPurple);
    final wr = whyRecommended;
    final why = wr == null ? null : exRow([wIc, exE(Text(wr, style: wSt))], 6);
    final col = exCol([
      exRow([ttl, bdg], 8),
      if (theme != null) BayHopChip(label: theme!),
      exTxt(description, _T.ink2, 3),
      ?why,
      if (facts.isNotEmpty) Wrap(spacing: 12, runSpacing: 6, children: facts),
      Row(mainAxisAlignment: .end, children: [sv, sh]),
    ], 7);
    final u = e?.photoUri?.toString();
    final pic = exImg(u, Icons.explore_rounded, 96, 96, title);
    final row = exRow([if (hasPq) exSq(96, pic), exE(col)], 12);
    final card = bayHopCard(padding: const .all(15), child: row);
    return exTap(card, () => onAction(actionName, data));
  }, client: client);
}

class PlaceStoryCard extends StatelessWidget {
  const PlaceStoryCard({
    required this.title,
    required this.placeQuery,
    required this.story,
    required this.onAction,
    this.whatToNotice,
    this.whoWouldLikeIt,
    this.nearestStop,
    this.weatherFit,
    this.nearbyPairings = const [],
    this.budgetLabel,
    this.confidence = 'estimated',
    this.client,
    super.key,
  });
  factory PlaceStoryCard.fromContext(CatalogItemContext ctx) {
    final m = j.map(ctx.data);
    return PlaceStoryCard(
      title: j.string(m['title'], 'Place'),
      placeQuery: j.string(m['placeQuery']),
      story: j.string(m['story']),
      whatToNotice: j.nullableString(m['whatToNotice']),
      whoWouldLikeIt: j.nullableString(m['whoWouldLikeIt']),
      nearestStop: j.nullableString(m['nearestStop']),
      weatherFit: j.nullableString(m['weatherFit']),
      nearbyPairings: j.stringList(m['nearbyPairings']).take(3).toList(),
      budgetLabel: j.nullableString(m['budgetLabel']),
      confidence: j.string(m['confidence'], 'estimated'),
      onAction: exploreActionDispatcher(ctx),
    );
  }
  final String title;
  final String placeQuery;
  final String story;
  final String? whatToNotice;
  final String? whoWouldLikeIt;
  final String? nearestStop;
  final String? weatherFit;
  final List<String> nearbyPairings;
  final String? budgetLabel;
  final String confidence;
  final GooglePlacesClient? client;
  final void Function(String actionName, JsonMap context) onAction;
  @override
  Widget build(BuildContext context) => ExPlaceEnricher(
    placeQuery,
    (ctx, e) {
      final (p, o) = (e?.place, e?.place.openNow);
      final open = o == null ? null : (o ? 'Open now' : 'Closed');
      final desc = p?.weekdayDescriptions ?? const [];
      final sc = ExploreContextScope.maybeOf(ctx);
      final day = (sc?.cityLocalTime ?? DateTime.now()).weekday - 1;
      final hours = day >= 0 && day < desc.length ? desc[day] : null;
      final cat = p != null && p.types.isNotEmpty
          ? j.typeLabel(p.types.first)
          : null;
      final saveCtx = <String, Object?>{
        'title': p?.displayName ?? title,
        'placeQuery': placeQuery,
        if (p != null) ...p.toJson(),
        'category': ?cat,
      }..removeWhere((_, v) => v == null);
      final it = ItineraryScope.maybeOf(ctx);
      final saved = it?.containsActionContext(saveCtx) ?? false;
      Widget pill(String l, [Color fg = _C.ink2]) =>
          ExplorePill(label: l, fg: fg, fontSize: 12, unknownAware: true);
      final chips = [
        if (p?.ratingLabel case final r?) pill(r),
        if (open != null) pill(open, o! ? _C.good : _C.warn),
        if (budgetLabel != null) pill(budgetLabel!),
      ];
      final secs = [
        ('WHAT TO NOTICE', whatToNotice),
        ("WHO IT'S FOR", whoWouldLikeIt),
        ('NEAREST TRANSIT STOP', nearestStop),
        ('WEATHER FIT', weatherFit),
        ('HOURS', hours),
      ];
      final fSt = exSt(13, _C.ink2, .w500, 1.3);
      final u = e?.photoUri?.toString();
      final pic = exImg(u, Icons.photo_camera_back_rounded, null, 180, title);
      final hero = exW(pic, 180);
      final conf = bayHopConfidenceFromJson(confidence);
      Widget tb(IconData i, String l, VoidCallback f) =>
          TextButton.icon(onPressed: f, icon: exIc(i), label: Text(l));
      final shD = {'title': title, 'story': story, 'placeQuery': placeQuery};
      void share() => onAction('share', shD);
      final sv = tb(
        saved ? _bmOn : Icons.bookmark_add_rounded,
        saved ? 'Saved' : 'Save',
        () => onAction('add_itinerary_stop', saveCtx),
      );
      final sh = tb(Icons.ios_share_rounded, 'Share', share);
      Widget pChip(String pr) {
        final d = {'query': 'Tell me about $pr near $title', 'placeQuery': pr};
        return exChip(pr, () => onAction('open_place', d));
      }

      final pairs = [for (final pr in nearbyPairings) pChip(pr)];
      final sfIc = exIc(Icons.accessible_rounded, 15, _C.aiBlue);
      final sfTx = Text('Step-free entrance', style: exSt(12.5, _C.ink, .w600));
      final bdg = BayHopConfidenceBadge(pill: true, confidence: conf);
      Widget sec(String l, String v) =>
          exCol([Text(l, style: _T.label), ExploreFactText(v, style: fSt)], 4);
      final col = exCol([
        exRow([exE(Text(title, style: _T.display())), bdg], 8),
        if (chips.isNotEmpty) exWrap(chips),
        Text(story, style: _T.ink2),
        for (final (l, v) in secs)
          if (v != null) sec(l, v),
        if (p?.wheelchairAccessibleEntrance == true) exRowC([sfIc, sfTx], 6),
        if (pairs.isNotEmpty)
          exCol([Text('PAIRS WELL WITH', style: _T.label), exWrap(pairs)], 6),
        exRow([sv, sh], 4),
      ], 11);
      return exCard0(exCol([hero, exPad(col)]));
    },
    client: client,
    maxPx: const (800, 480),
  );
}
