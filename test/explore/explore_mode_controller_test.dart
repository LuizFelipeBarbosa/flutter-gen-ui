import 'dart:async';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/weather/weather.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ExploreModeController', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test(
      'records a history snapshot per generated result and goes back',
      () async {
        final harness = _Harness(
          responses: [
            _summarySurface('s1', 'First branch'),
            _summarySurface('s2', 'Second branch'),
          ],
        );
        addTearDown(harness.dispose);

        harness.controller.sendMessage('Nearby ideas');
        await harness.pumpQueue();

        expect(harness.controller.selectedSnapshot, isNotNull);
        expect(harness.controller.selectedSnapshot!.request, 'Nearby ideas');
        expect(harness.controller.canGoBack, isFalse);

        harness.controller.sendMessage('Food ideas');
        await harness.pumpQueue();

        expect(harness.controller.canGoBack, isTrue);
        expect(harness.controller.selectedSnapshot!.request, 'Food ideas');
        expect(harness.controller.latestRequest, 'Food ideas');

        harness.controller.goBack();
        expect(harness.controller.selectedSnapshot!.request, 'Nearby ideas');
        expect(harness.controller.canGoBack, isFalse);
      },
    );

    test('a failed turn leaves history untouched', () async {
      const invalidEnvelope = '''
```json
[{"version":"v0.9"}]
```
''';
      final harness = _Harness(
        responses: [
          _summarySurface('s1', 'First branch'),
          invalidEnvelope,
          invalidEnvelope,
        ],
      );
      addTearDown(harness.dispose);

      harness.controller.sendMessage('Nearby ideas');
      await harness.pumpQueue();
      harness.controller.sendMessage('Broken request');
      await harness.pumpQueue();

      expect(harness.controller.state.value.error, isNotNull);
      expect(harness.controller.selectedSnapshot!.request, 'Nearby ideas');
    });

    test(
      'uses the explore context in the model prompt when provided',
      () async {
        final harness = _Harness(
          responses: [_summarySurface('s1', 'First branch')],
          withContext: true,
        );
        addTearDown(harness.dispose);

        harness.controller.sendMessage('Nearby ideas');
        await harness.pumpQueue();

        final prompt = harness.client.promptLog.single;
        expect(prompt, contains('City: Oakland, US'));
        expect(prompt, contains('User mode:'));
        expect(prompt, contains('Grounding:'));
      },
    );

    test('activating auto-generates one overview per city', () async {
      final harness = _Harness(
        responses: [_summarySurface('s1', 'Overview')],
        withContext: true,
      );
      addTearDown(harness.dispose);

      harness.controller.isActive = true;
      await harness.pumpQueue();

      expect(harness.client.promptLog, hasLength(1));
      expect(
        harness.client.promptLog.single,
        contains('personalized Explore overview for Oakland, US'),
      );

      // Re-activating or re-requesting does not fire another overview.
      harness.controller.isActive = false;
      harness.controller.isActive = true;
      harness.controller.ensureOverview();
      await harness.pumpQueue();
      expect(harness.client.promptLog, hasLength(1));
    });

    test('a city change resets the conversation and regenerates', () async {
      final harness = _Harness(
        responses: [
          _summarySurface('s1', 'Oakland overview'),
          _summarySurface('s1', 'Tokyo overview'),
        ],
        withContext: true,
      );
      addTearDown(harness.dispose);

      harness.controller.isActive = true;
      await harness.pumpQueue();
      expect(harness.controller.selectedSnapshot, isNotNull);

      harness.cityController!.value = _tokyo;
      await harness.pumpQueue();

      expect(harness.client.promptLog, hasLength(2));
      final prompt = harness.client.promptLog[1];
      expect(prompt, contains('CITY CHANGED to Tokyo, JP'));
      expect(prompt, contains('overview for Tokyo, JP'));

      // The old city's snapshots and model history are gone: only the new
      // turn remains, and there is nothing to go back to.
      expect(harness.controller.canGoBack, isFalse);
      expect(harness.client.history, hasLength(2));
      expect(harness.controller.selectedSnapshot!.request, contains('Tokyo'));
    });

    test(
      "a city change mid-turn discards the old city's trailing snapshot",
      () async {
        final harness = _Harness.blocking();
        addTearDown(harness.dispose);

        // Start the Oakland overview but keep its model stream blocked.
        harness.controller.isActive = true;
        await harness.blockingClient.waitForStartedCount(1);

        // Switch cities while that turn is still in flight.
        harness.cityController!.value = _tokyo;
        await harness.pumpQueue();

        // Now let the stale Oakland turn finish; its snapshot must not
        // survive the reset, and the Tokyo overview follows.
        harness.blockingClient.completeCurrent(
          _summarySurface('s1', 'Oakland overview'),
        );
        await harness.blockingClient.waitForStartedCount(2);
        harness.blockingClient.completeCurrent(
          _summarySurface('s1', 'Tokyo overview'),
        );
        await harness.pumpQueue();

        expect(harness.controller.canGoBack, isFalse);
        expect(harness.controller.selectedSnapshot, isNotNull);
        expect(harness.controller.selectedSnapshot!.request, contains('Tokyo'));
        // Model history holds only the Tokyo turn.
        expect(harness.blockingClient.history, hasLength(2));
        expect(harness.blockingClient.history.first.text, contains('Tokyo'));
      },
    );

    test('sendMessage clears stale search pins', () async {
      final harness = _Harness(
        responses: [_summarySurface('s1', 'First branch')],
      );
      addTearDown(harness.dispose);

      harness.placeOverlay.showSearchResults(const [
        MapPlaceMarker(
          id: 'p1',
          label: 'Place',
          coordinate: LocationCoordinate(latitude: 37.78, longitude: -122.4),
          kind: MapPlaceMarkerKind.searchResult,
        ),
      ]);

      harness.controller.sendMessage('Nearby ideas');
      await harness.pumpQueue();

      expect(harness.placeOverlay.searchResultMarkers, isEmpty);
    });

    test('restore hit prevents a duplicate automatic overview', () async {
      final preferences = await SharedPreferences.getInstance();
      await ExploreSessionStore(
        preferencesLoader: () async => preferences,
      ).save(
        StoredExploreSession(
          cityKey: _cityKeyForTest(_oakland),
          latestRequest: 'Stored Oakland overview',
          history: [
            const ModelMessage.user('stored overview request'),
            ModelMessage.model(_summarySurface('saved', 'Saved guide')),
          ],
        ),
      );
      final preferencesGate = Completer<SharedPreferences>();
      final harness = _Harness(
        responses: [_summarySurface('duplicate', 'Duplicate guide')],
        withContext: true,
        sessionStore: ExploreSessionStore(
          preferencesLoader: () => preferencesGate.future,
        ),
      );
      addTearDown(harness.dispose);

      harness.controller.isActive = true;
      expect(harness.client.promptLog, isEmpty);

      preferencesGate.complete(preferences);
      await harness.pumpQueue();

      expect(harness.client.promptLog, isEmpty);
      expect(harness.controller.selectedSnapshot, isNotNull);
      expect(
        harness.controller.selectedSnapshot!.signature,
        contains('Saved guide'),
      );
      expect(harness.controller.state.value.surfaces, ['saved']);
    });

    test('restore miss falls through to the automatic overview', () async {
      final harness = _Harness(
        responses: [_summarySurface('overview', 'Fresh overview')],
        withContext: true,
      );
      addTearDown(harness.dispose);

      harness.controller.isActive = true;
      await harness.pumpQueue();

      expect(harness.client.promptLog, hasLength(1));
      expect(
        harness.client.promptLog.single,
        contains('personalized Explore overview for Oakland, US'),
      );
      expect(harness.controller.state.value.surfaces, ['overview']);
    });

    test('city change deletes the stored session', () async {
      final store = ExploreSessionStore();
      await store.save(
        StoredExploreSession(
          cityKey: _cityKeyForTest(_oakland),
          latestRequest: 'Stored Oakland overview',
          history: [
            const ModelMessage.user('stored overview request'),
            ModelMessage.model(_summarySurface('saved', 'Saved guide')),
          ],
        ),
      );
      final harness = _Harness(
        responses: const [],
        withContext: true,
        sessionStore: store,
      );
      addTearDown(harness.dispose);
      await harness.pumpQueue();

      harness.cityController!.value = _tokyo;
      await harness.pumpQueue();

      expect(await ExploreSessionStore().load(), isNull);
    });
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

String _cityKeyForTest(SelectedCity city) {
  return '${city.name}|${city.latitude.toStringAsFixed(3)}|'
      '${city.longitude.toStringAsFixed(3)}';
}

class _Harness {
  _Harness({
    required List<String> responses,
    bool withContext = false,
    ExploreSessionStore? sessionStore,
  }) : this._(
         responses: responses,
         withContext: withContext,
         blocking: false,
         sessionStore: sessionStore,
       );

  _Harness.blocking()
    : this._(
        responses: const [],
        withContext: true,
        blocking: true,
        sessionStore: null,
      );

  _Harness._({
    required List<String> responses,
    required bool withContext,
    required bool blocking,
    required ExploreSessionStore? sessionStore,
  }) {
    if (withContext) {
      cityController = SelectedCityController(_oakland);
      preferences = ExplorePreferencesController();
      exploreContext = ExploreContextController(
        cityController: cityController!,
        preferencesController: preferences!,
        locationListenable: location,
        forecastClient: _StubForecastClient(),
        now: () => DateTime(2026, 6, 27, 9),
      );
    }
    controller = ExploreModeController(
      locationListenable: location,
      itineraryController: itinerary,
      placeOverlayController: placeOverlay,
      exploreContext: exploreContext,
      sessionStore: sessionStore,
      modelClientBuilder: ({required systemPrompt}) {
        if (blocking) {
          return blockingClient = _BlockingModelClient(
            systemPrompt: systemPrompt,
          );
        }
        return client = _ScriptedModelClient(
          systemPrompt: systemPrompt,
          responses: responses,
        );
      },
    );
  }

  final ValueNotifier<LocationSnapshot> location = ValueNotifier(
    LocationSnapshot.idle(capturedAt: DateTime(2026, 6, 27, 9)),
  );
  final itinerary = ItineraryController();
  final placeOverlay = MapPlaceOverlayController();
  SelectedCityController? cityController;
  ExplorePreferencesController? preferences;
  ExploreContextController? exploreContext;
  late final ExploreModeController controller;
  late final _ScriptedModelClient client;
  late final _BlockingModelClient blockingClient;

  Future<void> pumpQueue() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() {
    controller.dispose();
    exploreContext?.dispose();
    cityController?.dispose();
    preferences?.dispose();
    itinerary.dispose();
    placeOverlay.dispose();
    location.dispose();
  }
}

class _StubForecastClient extends OpenMeteoForecastClient {
  @override
  Future<WeatherSnapshot> fetchCurrent({
    required double latitude,
    required double longitude,
  }) async {
    return WeatherSnapshot(
      fetchedAt: DateTime(2026, 6, 27, 9),
      temperatureC: 18,
      weatherCode: 61,
      utcOffsetSeconds: 0,
    );
  }
}

String _summarySurface(String surfaceId, String title) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"GeneratedExperienceCard","title":"$title","description":"Pick the next branch.","query":"continue"}]}}
]
```
''';
}

/// Blocks each turn until the test releases it with [completeCurrent].
class _BlockingModelClient extends ModelClient {
  _BlockingModelClient({required super.systemPrompt});

  final _startWaiters = <Completer<void>>[];
  Completer<String>? _currentResponse;
  int _startedGenerations = 0;

  Future<void> waitForStartedCount(int count) async {
    if (_startedGenerations >= count) return;
    final completer = Completer<void>();
    _startWaiters.add(completer);
    await completer.future;
  }

  void completeCurrent(String response) {
    final current = _currentResponse;
    if (current == null) fail('No model response is waiting.');
    _currentResponse = null;
    current.complete(response);
  }

  @override
  Stream<String> generateResponse() async* {
    _startedGenerations++;
    for (final waiter in _startWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _startWaiters.clear();

    final response = Completer<String>();
    _currentResponse = response;
    yield await response.future;
  }

  @override
  void dispose() {}
}

class _ScriptedModelClient extends ModelClient {
  _ScriptedModelClient({
    required super.systemPrompt,
    required this.responses,
  });

  final List<String> responses;
  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final turn = _turn++;
    if (turn < responses.length) yield responses[turn];
  }

  @override
  void dispose() {}
}
