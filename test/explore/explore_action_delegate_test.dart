import 'package:bayhop/explore/explore_sheet_content.dart';
import 'package:bayhop/explore/game_progress.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  group('ExploreActionDelegate', () {
    testWidgets('save_experience adds the stop to the itinerary', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      final handled = harness.dispatch('save_experience', {
        'title': 'LX Factory',
        'formattedAddress': 'R. Rodrigues de Faria 103, Lisbon',
        'latitude': 38.7037,
        'longitude': -9.1782,
      });

      expect(handled, isTrue);
      expect(harness.itinerary.value, hasLength(1));
      expect(harness.itinerary.value.single.title, 'LX Factory');
      await tester.pump();
      expect(find.text('Added to itinerary'), findsOneWidget);
    });

    testWidgets('share copies formatted text to the clipboard', (
      tester,
    ) async {
      final clipboardLog = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map<Object?, Object?>;
            clipboardLog.add(args['text']! as String);
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final harness = await _DelegateHarness.pump(tester);
      final handled = harness.dispatch('share', {
        'title': 'LX Factory',
        'story': 'A fabric works reborn as studios and cafes.',
      });
      await tester.pump();

      expect(handled, isTrue);
      expect(clipboardLog, hasLength(1));
      expect(clipboardLog.single, contains('LX Factory'));
      expect(clipboardLog.single, contains('BayHop Explore'));
      expect(find.text('Copied to clipboard'), findsOneWidget);
    });

    testWidgets('start_navigation converts timeline stops in order', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      final handled = harness.dispatch('start_navigation', {
        'title': 'Rainy Alfama afternoon',
        'stops': [
          {'title': 'Museu do Aljube', 'latitude': 38.7, 'longitude': -9.13},
          {'title': 'Pastelaria Santo Antonio'},
        ],
      });

      expect(handled, isTrue);
      expect(harness.navigatedStops, hasLength(1));
      final stops = harness.navigatedStops.single;
      expect(stops.map((stop) => stop.title), [
        'Museu do Aljube',
        'Pastelaria Santo Antonio',
      ]);
      // Navigation must not mutate the saved itinerary.
      expect(harness.itinerary.value, isEmpty);
    });

    testWidgets('start_navigation routes a single grounded destination', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      harness.dispatch('start_navigation', {
        'originLabel': 'Rossio',
        'destinationLabel': 'LX Factory',
        'latitude': 38.7037,
        'longitude': -9.1782,
      });

      expect(harness.navigatedStops, hasLength(1));
      expect(harness.navigatedStops.single.single.title, 'LX Factory');
    });

    testWidgets('start_navigation with nothing usable shows a snackbar', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      harness.dispatch('start_navigation', {'originLabel': 'Rossio'});
      await tester.pump();

      expect(harness.navigatedStops, isEmpty);
      expect(find.text('Nothing to navigate to yet'), findsOneWidget);
    });

    testWidgets('game_start then game_check awards the badge', (tester) async {
      final harness = await _DelegateHarness.pump(tester);

      harness.dispatch('game_start', {
        'gameType': 'line_crawl',
        'title': 'Tram 28 Line Crawl',
        'reward': 'Tram Tamer badge',
        'checkpoints': [
          {'label': 'Graca viewpoint'},
          {'label': 'Se Cathedral'},
        ],
      });
      expect(harness.games.value.active?.title, 'Tram 28 Line Crawl');

      harness.dispatch('game_check', {
        'index': 0,
        'title': 'Tram 28 Line Crawl',
      });
      expect(harness.games.value.active?.completedCount, 1);
      expect(harness.games.value.badges, isEmpty);

      harness.dispatch('game_check', {
        'index': 1,
        'title': 'Tram 28 Line Crawl',
      });
      expect(harness.games.value.badges, hasLength(1));

      // The badge snackbar is queued behind the earlier "Game on!" one;
      // pump in steps so both snackbar animations can run through.
      final badgeText = find.text('Badge earned: Tram Tamer badge');
      for (var i = 0; i < 12 && badgeText.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(badgeText, findsOneWidget);
    });

    testWidgets('game_check without a matching active game prompts start', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      harness.dispatch('game_check', {'index': 0, 'title': 'Mystery'});
      await tester.pump();

      expect(find.text('Tap Start game first'), findsOneWidget);
    });

    testWidgets('applies a move, remove, and replace batch on approval', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);
      harness.itinerary.replaceAll(const [
        ItineraryStop(localId: 'museum', title: 'Museum'),
        ItineraryStop(localId: 'cafe', title: 'Cafe'),
        ItineraryStop(localId: 'park', title: 'Park'),
      ]);

      final handled = harness.dispatch('apply_itinerary_edits', {
        'operations': [
          {'op': 'move', 'targetTitle': '  PARK  ', 'newIndex': 0},
          {'op': 'remove', 'targetTitle': 'Cafe'},
          {
            'op': 'replace',
            'targetTitle': 'Museum',
            'replacement': {
              'title': 'Gallery',
              'placeQuery': 'Gallery Oakland',
              'category': 'Art',
              'durationMinutes': 45,
            },
          },
        ],
      });
      await tester.pump();

      expect(handled, isTrue);
      expect(
        harness.itinerary.value.map((stop) => stop.title),
        ['Park', 'Gallery'],
      );
      expect(harness.itinerary.value.last.category, 'Art');
      expect(harness.itinerary.value.last.durationMinutes, 45);
      expect(find.text('Applied 3 of 3 changes'), findsOneWidget);
    });

    testWidgets('skips unmatched edits and reports the applied count', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);
      harness.itinerary.replaceAll(const [
        ItineraryStop(localId: 'museum', title: 'Museum'),
        ItineraryStop(localId: 'cafe', title: 'Cafe'),
        ItineraryStop(localId: 'park', title: 'Park'),
      ]);

      final handled = harness.dispatch('apply_itinerary_edits', {
        'operations': [
          {'op': 'move', 'targetTitle': 'Park', 'newIndex': 0},
          {'op': 'remove', 'targetTitle': 'Missing stop'},
          {
            'op': 'replace',
            'targetTitle': 'Museum',
            'replacement': {'title': 'Gallery'},
          },
        ],
      });
      await tester.pump();

      expect(handled, isTrue);
      expect(
        harness.itinerary.value.map((stop) => stop.title),
        ['Park', 'Gallery', 'Cafe'],
      );
      expect(find.text('Applied 2 of 3 changes'), findsOneWidget);
    });

    testWidgets('branch actions fall through to the model turn', (
      tester,
    ) async {
      final harness = await _DelegateHarness.pump(tester);

      expect(
        harness.dispatch('open_experience', {'query': 'continue'}),
        isFalse,
      );
      expect(
        harness.dispatch('regenerate', {'instruction': 'cheaper'}),
        isFalse,
      );
    });
  });
}

class _DelegateHarness {
  _DelegateHarness._(this.context);

  static Future<_DelegateHarness> pump(WidgetTester tester) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              capturedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    final harness = _DelegateHarness._(capturedContext);
    addTearDown(harness.itinerary.dispose);
    addTearDown(harness.games.dispose);
    return harness;
  }

  final BuildContext context;
  final itinerary = ItineraryController();
  final games = GameProgressController(now: () => DateTime(2026, 7, 4, 10));
  final navigatedStops = <List<ItineraryStop>>[];

  late final ExploreActionDelegate delegate = ExploreActionDelegate(
    itinerary,
    onStartNavigation: navigatedStops.add,
    gameProgress: games,
  );

  bool dispatch(String name, Map<String, Object?> actionContext) {
    return delegate.handleEvent(
      context,
      UserActionEvent(
        name: name,
        sourceComponentId: 'root',
        context: actionContext,
      ),
      _FakeSurfaceContext(),
      (_, _, _, _) => const SizedBox.shrink(),
    );
  }
}

/// The delegate never touches the surface context; any access throws.
class _FakeSurfaceContext implements SurfaceContext {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('SurfaceContext should not be used');
}
