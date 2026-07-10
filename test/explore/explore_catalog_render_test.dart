import 'package:bayhop/explore/explore_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';

void main() {
  final cases = [
    (item: exploreHeroCardItem, expectedText: 'Lisbon'),
    (item: contextChipRowItem, expectedText: 'Rainy'),
    (
      item: generatedExperienceCardItem,
      expectedText: 'Alfama fado-and-tiles wander',
    ),
    (item: placeStoryCardItem, expectedText: 'LX Factory'),
    (item: transitRoutePreviewItem(), expectedText: 'LX Factory'),
    (
      item: generatedItineraryTimelineItem,
      expectedText: 'Rainy Alfama afternoon',
    ),
    (
      item: itineraryEditProposalItem,
      expectedText: 'cuts backtracking between Alfama and Baixa',
    ),
    (item: interactiveGameCardItem, expectedText: 'Tram 28 Line Crawl'),
    (
      item: contextInfoPanelItem,
      expectedText: 'Sunday: many small shops close early.',
    ),
    (item: regenerationActionsItem, expectedText: 'Make it cheaper'),
    (item: explorePlaceSearchItem, expectedText: 'Coffee nearby'),
    (
      item: exploreMapSpotlightItem,
      expectedText: 'Lisbon viewpoints to compare',
    ),
  ];

  for (final testCase in cases) {
    testWidgets('${testCase.item.name} renders its catalog example', (
      tester,
    ) async {
      final dependencies = GenUiTestDependencies();
      addTearDown(dependencies.dispose);
      final catalog = buildExploreCatalog();
      final response = canonicalA2uiEnvelope(
        surfaceId: 'explore-${testCase.item.name}',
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
