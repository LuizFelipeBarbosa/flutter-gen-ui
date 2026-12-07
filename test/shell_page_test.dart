import 'dart:async';

import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_store.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('waits for saved itinerary and publishes coordinate markers', (
    tester,
  ) async {
    final overlay = MapPlaceOverlayController();
    addTearDown(overlay.dispose);
    final store = _DeferredItineraryStore(const [
      ItineraryStop(
        localId: 'stop-1',
        title: 'Coffee',
        address: 'San Francisco, CA',
        durationMinutes: 30,
        latitude: 37.776,
        longitude: -122.424,
      ),
      ItineraryStop(localId: 'stop-2', title: 'No coordinate stop'),
      ItineraryStop(
        localId: 'stop-3',
        title: 'Museum',
        category: 'Art',
        latitude: 37.785,
        longitude: -122.401,
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: BayHopShellPage(
          itineraryStore: store,
          placeOverlayController: overlay,
        ),
      ),
    );

    const spinner = ValueKey('itinerary-loading-indicator');
    expect(find.byKey(spinner), findsOneWidget);
    expect(find.byKey(const ValueKey('itinerary-badge')), findsNothing);
    expect(store.saveCalls, 0);

    store.complete();
    await pumpUntil(tester, () => overlay.savedItineraryMarkers.length == 2);

    expect(find.byKey(spinner), findsNothing);
    expect(find.byKey(const ValueKey('itinerary-badge')), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(store.saveCalls, 0);
    expect(
      overlay.savedItineraryMarkers.map((m) => (m.id, m.sequence)),
      [('stop-1', 1), ('stop-3', 3)],
    );
    expect(overlay.savedItineraryMarkers.last.subtitle, 'Art');
  });
}

class _DeferredItineraryStore extends ItineraryStore {
  _DeferredItineraryStore(this.stops);
  final List<ItineraryStop> stops;
  final _completer = Completer<List<ItineraryStop>>();
  int saveCalls = 0;

  void complete() => _completer.complete(stops);

  @override
  Future<List<ItineraryStop>> load() => _completer.future;

  @override
  Future<void> save(List<ItineraryStop> stops) async => saveCalls++;
}
