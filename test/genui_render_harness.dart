import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';
import 'package:http/testing.dart';

/// Wraps a catalog item's components array in the production A2UI envelope.
String canonicalA2uiEnvelope({
  required String surfaceId,
  required String catalogId,
  required String componentsJson,
}) {
  final decodedComponents = jsonDecode(componentsJson);
  if (decodedComponents is! List<Object?>) {
    throw const FormatException('Catalog example data must be a JSON array.');
  }

  return '''
```json
${jsonEncode([
    {
      'version': 'v0.9',
      'createSurface': {
        'surfaceId': surfaceId,
        'catalogId': catalogId,
        'sendDataModel': true,
      },
    },
    {
      'version': 'v0.9',
      'updateComponents': {
        'surfaceId': surfaceId,
        'components': decodedComponents,
      },
    },
  ])}
```
''';
}

/// Parses a complete response, drives a real controller, and pumps its Surface.
Future<SurfaceContext> pumpSurfaceFromA2ui(
  WidgetTester tester, {
  required Catalog catalog,
  required String response,
  Widget Function(Widget surface)? wrap,
}) async {
  final controller = SurfaceController(catalogs: [catalog]);
  addTearDown(controller.dispose);

  final parsed = parseA2uiResponse(response);
  expect(parsed.firstError, isNull);
  expect(parsed.text, isEmpty);
  expect(parsed.messages, isNotEmpty);

  parsed.messages.forEach(controller.handleMessage);

  final surfaceIds = controller.activeSurfaceIds.toList(growable: false);
  expect(surfaceIds, hasLength(1));
  final surfaceContext = controller.contextFor(surfaceIds.single);
  final surface = Surface(surfaceContext: surfaceContext);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: wrap?.call(surface) ?? surface,
        ),
      ),
    ),
  );
  // Bounded pumps flush the fake clients' futures without waiting on cards
  // that legitimately own polling timers or repeating visual animations.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();

  return surfaceContext;
}

/// Offline dependencies shared by production catalog widgets in render tests.
class GenUiTestDependencies {
  final placesClient = FakeGooglePlacesClient();
  final departuresClient = FakeLiveDeparturesClient();
  final mapOverlayController = MapPlaceOverlayController();

  Widget wrap(Widget child) {
    return PlacesScope(
      client: placesClient,
      child: LiveDeparturesScope(
        client: departuresClient,
        child: MapPlaceOverlayScope(
          controller: mapOverlayController,
          child: child,
        ),
      ),
    );
  }

  void dispose() {
    placesClient.close();
    departuresClient.close();
    mapOverlayController.dispose();
  }
}

class FakeGooglePlacesClient extends GooglePlacesClient {
  FakeGooglePlacesClient()
    : this._(
        MockClient(
          (_) async => throw StateError('Unexpected Places HTTP request.'),
        ),
      );

  FakeGooglePlacesClient._(this._httpClient)
    : super(
        apiKey: 'test-key',
        httpClient: _httpClient,
      );

  final MockClient _httpClient;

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
    return const [];
  }

  @override
  void close() => _httpClient.close();
}

class FakeLiveDeparturesClient extends LiveDeparturesClient {
  FakeLiveDeparturesClient()
    : this._(
        MockClient(
          (_) async => throw StateError('Unexpected departures HTTP request.'),
        ),
      );

  FakeLiveDeparturesClient._(this._httpClient) : super(httpClient: _httpClient);

  final MockClient _httpClient;

  @override
  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) async {
    return const LiveDepartureBoard(
      station: 'Embarcadero',
      departures: [
        LiveDeparture(
          line: 'bart-red',
          destination: 'Richmond',
          minutes: 4,
        ),
      ],
    );
  }

  @override
  void close() => _httpClient.close();
}
