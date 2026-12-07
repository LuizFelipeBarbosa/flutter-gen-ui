import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('handles save, share, nav, game, edits, fall-through', (t) async {
    final clip = <String>[];
    final m = t.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (c) async {
        if (c.method == 'Clipboard.setData') {
          clip.add((c.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
    addTearDown(
      () => m.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final it = ItineraryController();
    final games = GameProgressController(now: testNow);
    final nav = <List<ItineraryStop>>[];
    addTearDown(() {
      it.dispose();
      games.dispose();
    });
    await pumpApp(t, const SizedBox());
    final ctx = t.element(find.byType(SizedBox));
    final d = ExploreActionDelegate(
      it,
      onStartNavigation: nav.add,
      gameProgress: games,
    );
    List<String> titles() => [for (final s in it.value) s.title];
    bool send(String n, Map<String, Object?> c) => d.handleEvent(
      ctx,
      UserActionEvent(name: n, sourceComponentId: 'root', context: c),
      FakeSurfaceContext(),
      (_, _, _, _) => const SizedBox(),
    );
    void ok(String n, Map<String, Object?> c) => expect(send(n, c), isTrue);
    Future<void> go(String n, Map<String, Object?> c, String msg) async {
      ok(n, c);
      await t.pump();
      expect(find.text(msg), findsOneWidget);
      ScaffoldMessenger.of(ctx).clearSnackBars();
    }

    Future<void> edits(List<Map<String, Object?>> o, String msg) =>
        go('apply_itinerary_edits', {'operations': o}, msg);

    await go('save_experience', _lx, 'Added to itinerary');
    expect(titles(), ['LX']);
    await go('share', {'title': 'LX', 'story': 'S.'}, 'Copied to clipboard');
    expect(clip.single, allOf(contains('LX'), contains('BayHop Explore')));
    expect(send('open_experience', {'query': 'go'}), isFalse);
    expect(send('regenerate', {'instruction': 'cheaper'}), isFalse);

    it.clear();
    const stops = [
      {'title': 'Museu', 'latitude': 38.7, 'longitude': -9.13},
      {'title': 'Cafe'},
    ];
    ok('start_navigation', {'title': 'Alfama', 'stops': stops});
    expect(nav.single.map((s) => s.title), ['Museu', 'Cafe']);
    expect(it.value, isEmpty);
    ok('start_navigation', {..._lx, 'destinationLabel': 'LX'});
    expect(nav.last.single.title, 'LX');
    await go('start_navigation', {
      'originLabel': 'R',
    }, 'Nothing to navigate to yet');
    expect(nav, hasLength(2));
    await go('game_check', {'index': 0, 'title': 'M'}, 'Tap Start game first');
    ok('game_start', const {
      'gameType': 'line_crawl',
      'title': 'T28',
      'reward': 'Tamer',
      'checkpoints': [
        {'label': 'Graca'},
        {'label': 'Se'},
      ],
    });
    expect(games.value.active?.title, 'T28');
    ScaffoldMessenger.of(ctx).clearSnackBars();
    ok('game_check', {'index': 0, 'title': 'T28'});
    expect(games.value.active?.completedCount, 1);
    expect(games.value.badges, isEmpty);
    await go('game_check', {'index': 1, 'title': 'T28'}, 'Badge earned: Tamer');
    expect(games.value.badges, hasLength(1));
    final seed = [
      for (final s in ['Museum', 'Cafe', 'Park'])
        ItineraryStop(localId: s, title: s),
    ];
    it.replaceAll(seed);
    final ops1 = [_mv('  PARK  '), _rm('Cafe'), _rep('Museum', 'Art', 45)];
    await edits(ops1, 'Applied 3 of 3 changes');
    expect(titles(), ['Park', 'Gallery']);
    final last = it.value.last;
    expect((last.category, last.durationMinutes), ('Art', 45));
    it.replaceAll(seed);
    final ops2 = [_mv('Park'), _rm('Missing'), _rep('Museum')];
    await edits(ops2, 'Applied 2 of 3 changes');
    expect(titles(), ['Park', 'Gallery', 'Cafe']);
  });
}

const Map<String, Object?> _lx = {
  'title': 'LX',
  'latitude': 38.7,
  'longitude': -9.17,
};
Map<String, Object?> _mv(String t) => {
  'op': 'move',
  'targetTitle': t,
  'newIndex': 0,
};
Map<String, Object?> _rm(String t) => {'op': 'remove', 'targetTitle': t};
Map<String, Object?> _rep(String t, [String? c, int? m]) => {
  'op': 'replace',
  'targetTitle': t,
  'replacement': {'title': 'Gallery', 'category': ?c, 'durationMinutes': ?m},
};
