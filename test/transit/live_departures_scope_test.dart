import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/places/google_places_client.dart';
import 'package:bayhop/places/place_result.dart';
import 'package:bayhop/places/places_scope.dart';
import 'package:bayhop/transit/live_departures_board.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LiveDeparturesScope', () {
    testWidgets('boards use the scope client and never close it', (
      tester,
    ) async {
      final client = _RecordingDeparturesClient();

      await tester.pumpWidget(
        _TestApp(
          child: LiveDeparturesScope(
            client: client,
            child: const LiveTransitDeparturesBoard(
              request: LiveDeparturesRequest.bart(stationAbbr: 'EMBR'),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(client.fetchCount, 1, reason: 'board fetched via the scope');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        client.closed,
        isFalse,
        reason: 'the shared client outlives the board',
      );
    });

    testWidgets('a widget-injected client wins over the scope', (tester) async {
      final scopeClient = _RecordingDeparturesClient();
      final injected = _RecordingDeparturesClient();

      await tester.pumpWidget(
        _TestApp(
          child: LiveDeparturesScope(
            client: scopeClient,
            child: LiveTransitDeparturesBoard(
              request: const LiveDeparturesRequest.bart(stationAbbr: 'EMBR'),
              client: injected,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(injected.fetchCount, 1);
      expect(scopeClient.fetchCount, 0);

      await tester.pumpWidget(const SizedBox.shrink());
      expect(injected.closed, isFalse, reason: 'injected clients stay open');
    });
  });

  group('PlacesScope', () {
    testWidgets('cards use the scope client and never close it', (
      tester,
    ) async {
      final client = _RecordingPlacesClient();

      await tester.pumpWidget(
        _TestApp(
          child: PlacesScope(
            client: client,
            child: ExplorerOptionCard(
              title: 'Ferry Building',
              query: 'ferry building',
              actionName: 'openOption',
              placeQuery: 'Ferry Building San Francisco',
              onAction: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pump();

      expect(client.searchCount, 1, reason: 'card searched via the scope');

      await tester.pumpWidget(const SizedBox.shrink());
      expect(
        client.closed,
        isFalse,
        reason: 'the shared client outlives the card',
      );
    });
  });
}

class _TestApp extends StatelessWidget {
  const _TestApp({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );
  }
}

class _RecordingDeparturesClient extends LiveDeparturesClient {
  int fetchCount = 0;
  bool closed = false;

  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) async {
    fetchCount += 1;
    return const LiveDepartureBoard(
      station: 'Embarcadero',
      departures: [
        LiveDeparture(line: 'bart-red', destination: 'Richmond', minutes: 4),
      ],
    );
  }

  @override
  void close() {
    closed = true;
  }
}

class _RecordingPlacesClient extends GooglePlacesClient {
  int searchCount = 0;
  bool closed = false;

  @override
  Future<List<PlaceResult>> searchText({
    required String query,
    int maxResultCount = 10,
    PlaceSearchCircle? locationBias,
    String? includedType,
    String? languageCode,
    String? regionCode,
    bool? openNow,
  }) async {
    searchCount += 1;
    return const [];
  }

  @override
  void close() {
    closed = true;
  }
}
