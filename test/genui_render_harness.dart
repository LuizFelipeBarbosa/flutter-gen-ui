import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/location/map_place_overlay.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import 'support/fakes.dart';

export 'support/fakes.dart' show FakeLiveDeparturesClient;

typedef FakeGooglePlacesClient = FakePlacesClient;

/// Wraps a catalog item's components array in the production A2UI envelope.
String canonicalA2uiEnvelope({
  required String surfaceId,
  required String catalogId,
  required String componentsJson,
}) {
  final decoded = jsonDecode(componentsJson);
  if (decoded is! List<Object?>) {
    throw const FormatException('Catalog example data must be a JSON array.');
  }
  return a2uiResponse(
    surfaceId,
    [for (final item in decoded) (item! as Map).cast<String, Object?>()],
    catalogId: catalogId,
  );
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
        body: SingleChildScrollView(child: wrap?.call(surface) ?? surface),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  return surfaceContext;
}

/// Offline dependencies shared by production catalog widgets in render tests.
class GenUiTestDependencies {
  final placesClient = FakePlacesClient();
  final departuresClient = FakeLiveDeparturesClient();
  final mapOverlayController = MapPlaceOverlayController();

  Widget wrap(Widget child) => PlacesScope(
    client: placesClient,
    child: LiveDeparturesScope(
      client: departuresClient,
      child: MapPlaceOverlayScope(
        controller: mapOverlayController,
        child: child,
      ),
    ),
  );

  void dispose() {
    placesClient.close();
    departuresClient.close();
    mapOverlayController.dispose();
  }
}
