import 'package:bayhop/catalog.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';

void main() {
  final cases = [
    (item: transitJourneyItem, expectedText: 'SFO'),
    (item: transitItineraryItem, expectedText: 'Ferry Building'),
    (item: transitDeparturesItem, expectedText: 'Embarcadero'),
    (item: transitLiveDeparturesItem, expectedText: 'Embarcadero'),
    (item: transitExploreBranchItem, expectedText: 'Explore near SFO'),
    (item: transitPlaceSearchItem, expectedText: 'Coffee near arrival'),
    (
      item: transitMapSpotlightItem,
      expectedText: 'Waterfront stops worth a look',
    ),
    (item: transitAlertItem, expectedText: '10-minute delays'),
    (item: transitNoteItem, expectedText: 'Caltrain and BART'),
    (item: suggestedFollowUpsItem, expectedText: '6 pm'),
  ];

  for (final testCase in cases) {
    testWidgets('${testCase.item.name} renders its catalog example', (
      tester,
    ) async {
      final dependencies = GenUiTestDependencies();
      addTearDown(dependencies.dispose);
      final catalog = buildCatalog();
      final response = canonicalA2uiEnvelope(
        surfaceId: 'transit-${testCase.item.name}',
        catalogId: catalog.catalogId ?? basicCatalogId,
        componentsJson: testCase.item.exampleData.first(),
      );

      await pumpSurfaceFromA2ui(
        tester,
        catalog: catalog,
        response: response,
        wrap: dependencies.wrap,
      );

      expect(tester.takeException(), isNull);
      expect(
        find.textContaining(testCase.expectedText),
        findsWidgets,
      );
    });
  }
}
