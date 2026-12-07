import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fakes.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('snapshots, pin clearing, back nav, failed turns', () async {
    const bad = '```json\n[{"version":"v0.9"}]\n```\n';
    final h = _H([_card('s1', 'A'), _card('s2', 'B'), bad, bad]);
    const pin = MapPlaceMarker(
      id: 'p1',
      label: 'Place',
      kind: MapPlaceMarkerKind.searchResult,
      coordinate: LocationCoordinate(latitude: 37.78, longitude: -122.4),
    );
    h.ov.showSearchResults(const [pin]);
    await h.ask('Nearby');
    expect(h.ov.searchResultMarkers, isEmpty);
    expect((h.req, h.ctrl.canGoBack), ('Nearby', false));
    await h.ask('Food');
    expect((h.ctrl.canGoBack, h.ctrl.latestRequest), (true, 'Food'));
    await h.ask('Broken');
    expect(h.ctrl.state.value.error, isNotNull);
    expect(h.req, 'Food');
    h.ctrl.goBack();
    expect((h.req, h.ctrl.canGoBack), ('Nearby', false));
  });

  test('context prompt, single overview, city change reset', () async {
    final h = _H([_card('s1', 'Oak')], ctx: true);
    h.ctrl.isActive = true;
    await h.pump();
    final p = h.client.promptLog.single;
    for (final s
        in 'City: Oakland, US|User mode:|Grounding:|overview for Oakland, US'
            .split('|')) {
      expect(p, contains(s));
    }
    expect(h.ctrl.state.value.surfaces, ['s1']);
    h.ctrl
      ..isActive = false
      ..isActive = true
      ..ensureOverview();
    await h.pump();
    expect(h.client.promptLog, hasLength(1));

    final store = InstantExploreSessionStore(initial: _saved());
    final h2 = _H([_card('t', 'Tokyo')], ctx: true, store: store);
    await h2.pump();
    h2.ctrl.isActive = true;
    await h2.pump();
    h2.city!.value = _tokyo;
    await h2.pump();
    expect(store.clearCalls, 1);
    final p2 = h2.client.promptLog.single;
    expect(p2, contains('CITY CHANGED to Tokyo, JP'));
    expect(p2, contains('overview for Tokyo, JP'));
    expect((h2.ctrl.canGoBack, h2.client.history.length), (false, 2));
    expect(h2.req, contains('Tokyo'));
  });

  test('city change mid-turn discards old snapshot', () async {
    final gates = <Completer<String>>[];
    final started = StreamController<int>.broadcast();
    addTearDown(started.close);
    Stream<String> onGen(int _, String _) {
      final c = Completer<String>();
      gates.add(c);
      started.add(gates.length);
      return Stream.fromFuture(c.future);
    }

    final h = _H(const [], ctx: true, onGen: onGen);
    h.ctrl.isActive = true;
    await h.pump();
    h.city!.value = _tokyo;
    await h.pump();
    gates[0].complete(_card('s1', 'Oak'));
    await started.stream.firstWhere((n) => n >= 2);
    gates[1].complete(_card('s1', 'Tok'));
    await h.pump();
    expect((h.ctrl.canGoBack, h.client.history.length), (false, 2));
    expect(h.req, contains('Tokyo'));
    expect(h.client.history.first.text, contains('Tokyo'));
  });

  test('restore hit, cold-boot hydration, deactivate mid-restore', () async {
    void check(_H h) {
      expect(h.client.promptLog, isEmpty);
      expect(h.ctrl.selectedSnapshot?.signature, contains('Saved guide'));
      expect(h.ctrl.state.value.surfaces, ['saved']);
    }

    final g1 = Completer<StoredExploreSession?>();
    final h1 = _H([_card('d', 'Dup')], ctx: true, store: _Gated(g1.future));
    h1.ctrl.isActive = true;
    expect(h1.client.promptLog, isEmpty);
    g1.complete(_saved());
    await h1.pump();
    check(h1);

    final store = InstantExploreSessionStore(initial: _saved());
    final h2 = _H([_card('f', 'New')], ctx: true, noCity: true, store: store);
    h2.city!.value = _oakland;
    h2.ctrl.isActive = true;
    await h2.pump();
    expect(store.clearCalls, 0);
    check(h2);

    final g3 = Completer<StoredExploreSession?>();
    final h3 = _H([_card('o', 'New')], ctx: true, store: _Gated(g3.future));
    h3.ctrl
      ..isActive = true
      ..isActive = false;
    g3.complete(null);
    await h3.pump();
    expect((h3.client.promptLog.length, h3.ctrl.selectedSnapshot), (0, null));
  });
}

const _oakland = SelectedCity(
  name: 'Oakland',
  countryCode: 'US',
  latitude: 37.8044,
  longitude: -122.2712,
  timezone: 'America/Los_Angeles',
);
const _tokyo = SelectedCity(
  name: 'Tokyo',
  countryCode: 'JP',
  latitude: 35.6762,
  longitude: 139.6503,
  timezone: 'Asia/Tokyo',
);
String _card(String id, String t) => a2uiResponse(id, [
  {'id': 'root', 'component': 'Text', 'text': t},
]);
StoredExploreSession _saved() => StoredExploreSession(
  cityKey: _oakland.cityKey,
  latestRequest: 'Stored',
  history: [
    const ModelMessage.user('stored'),
    ModelMessage.model(_card('saved', 'Saved guide')),
  ],
);

class _Gated extends InstantExploreSessionStore {
  _Gated(this._f);
  final Future<StoredExploreSession?> _f;
  @override
  Future<StoredExploreSession?> load() => _f;
}

class _H {
  _H(
    List<String> res, {
    bool ctx = false,
    bool noCity = false,
    ExploreSessionStore? store,
    Stream<String> Function(int, String)? onGen,
  }) {
    ExplorePreferencesController? prefs;
    ExploreContextController? ec;
    if (ctx) {
      city = SelectedCityController(noCity ? null : _oakland);
      prefs = ExplorePreferencesController();
      ec = ExploreContextController(
        cityController: city!,
        preferencesController: prefs,
        locationListenable: loc,
        forecastClient: FakeForecastClient(),
        now: testNow,
      );
    }
    ctrl = ExploreModeController(
      location: loc,
      itineraryController: it,
      placeOverlayController: ov,
      exploreContext: ec,
      sessionStore: store,
      modelClientBuilder: ({required systemPrompt}) =>
          client = ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: res,
            onGenerate: onGen,
          ),
    );
    addTearDown(() {
      for (final c in <ChangeNotifier?>[ctrl, ec, city, prefs, it, ov, loc]) {
        c?.dispose();
      }
    });
  }

  final ValueNotifier<LocationSnapshot> loc = ValueNotifier(
    LocationSnapshot.idle(capturedAt: testNow()),
  );
  final it = ItineraryController();
  final ov = MapPlaceOverlayController();
  SelectedCityController? city;
  late final ExploreModeController ctrl;
  late final ScriptedModelClient client;
  String? get req => ctrl.selectedSnapshot?.request;

  Future<void> ask(String m) {
    ctrl.sendMessage(m);
    return pump();
  }

  Future<void> pump() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }
}
