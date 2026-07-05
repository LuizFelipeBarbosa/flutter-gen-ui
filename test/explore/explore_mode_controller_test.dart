import 'package:bayhop/explore/explore_mode_controller.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  group('ExploreModeController', () {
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
      final harness = _Harness(
        responses: [
          _summarySurface('s1', 'First branch'),
          'prose only',
          'prose only again',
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
  });
}

class _Harness {
  _Harness({required List<String> responses}) {
    controller = ExploreModeController(
      locationListenable: location,
      itineraryController: itinerary,
      placeOverlayController: placeOverlay,
      modelClientBuilder: ({required systemPrompt}) {
        return _ScriptedModelClient(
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
  late final ExploreModeController controller;

  Future<void> pumpQueue() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  void dispose() {
    controller.dispose();
    itinerary.dispose();
    placeOverlay.dispose();
    location.dispose();
  }
}

String _summarySurface(String surfaceId, String title) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[{"id":"root","component":"ExploreSummary","title":"$title","summary":"Pick the next branch."}]}}
]
```
''';
}

class _ScriptedModelClient extends ModelClient {
  _ScriptedModelClient({
    required super.systemPrompt,
    required this.responses,
  });

  final List<String> responses;
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    final turn = _turn++;
    if (turn < responses.length) yield responses[turn];
  }

  @override
  void dispose() {}
}
