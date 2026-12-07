import 'package:bayhop/catalog.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/genui/creative_catalog_widgets.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/prompt.dart' as transit;
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';

void main() {
  test('catalog isolation, schemas, prompts, examples, and budget', () {
    Set<String> names(Catalog c) => {for (final i in c.items) i.name};
    final basic = names(BasicCatalogItems.asCatalog());
    final explore = names(buildExploreCatalog());
    final transitNames = names(buildCatalog());
    expect(
      explore.difference(basic),
      unorderedEquals(
        'ExploreHeroCard|ContextChipRow|GeneratedExperienceCard|PlaceStoryCard|'
                'TransitRoutePreview|GeneratedItineraryTimeline|'
                'ItineraryEditProposal|InteractiveGameCard|ContextInfoPanel|'
                'RegenerationActions|ExplorePlaceSearch|MapSpotlight|'
                'SectionCard|ComparisonMatrix|StatStrip|QuickBuilderCard'
            .split('|'),
      ),
    );
    // Pruned basic widgets should not bloat the catalog schema.
    for (final removed in const ['AudioPlayer', 'Image', 'Video', 'Icon']) {
      expect(explore, isNot(contains(removed)));
      expect(transitNames, isNot(contains(removed)));
    }
    for (final n in const ['TransitExploreBranch', 'TransitPlaceSearch']) {
      expect(explore, isNot(contains(n)));
      expect(transitNames, contains(n));
    }
    for (final n in const [
      'ExploreHeroCard',
      'GeneratedExperienceCard',
      'TransitSummary',
    ]) {
      expect(transitNames, isNot(contains(n)));
    }

    final placeSchema = explorePlaceSearchItem.dataSchema.toJson();
    for (final k in 'layout|carousel|mosaic|Google Map markers'.split('|')) {
      expect(placeSchema, contains(k));
    }
    final spotSchema = exploreMapSpotlightItem.dataSchema.toJson();
    expect(spotSchema, allOf(contains('placeQuery'), contains('focusZoom')));
    for (final k in '"lat"|"lng"|"latitude"|"longitude"'.split('|')) {
      expect(spotSchema, isNot(contains(k)));
    }
    final sys = _norm(exploreSystemPrompt);
    final cat = _norm(buildExploreCatalog().systemPromptFragments.join('\n'));
    for (final p in [
      'MUST be the literal string "unknown"',
      'should say whyRecommended',
      'Never auto-save',
      'gets a placeQuery with the city name included',
    ]) {
      expect(sys, contains(p));
    }
    for (final p in [
      'coordinate-bearing',
      'unknown facts stay "unknown"',
      'Always fill whyRecommended from the supplied context',
      'Never auto-save',
      'stop titles that appear literally',
      'never invent target stops',
      'at most one ItineraryEditProposal per response',
      'nothing is applied until the user',
      'MapSpotlight',
      'at most one MapSpotlight',
      'both the place name and its city',
      'placeQuery always includes the city name',
    ]) {
      expect(cat, contains(p));
    }
    final exText = [
      for (final i in buildExploreCatalog().items)
        for (final ex in i.exampleData) ex(),
      exploreSystemPrompt,
    ].join('\n');
    expect(exText, isNot(contains('unsplash.com')));
    final expLen = buildGenUiSystemPrompt(
      catalog: buildExploreCatalog(),
      appPrompt: exploreSystemPrompt,
    ).length;
    final trLen = buildGenUiSystemPrompt(
      catalog: buildCatalog(),
      appPrompt: transit.systemPrompt,
    ).length;
    expect(expLen, allOf(lessThan(60000), lessThan(trLen * 1.3)));
  });

  testWidgets('all 16 catalog examples render cleanly', (t) async {
    final deps = GenUiTestDependencies();
    addTearDown(deps.dispose);
    final catalog = buildExploreCatalog();
    final catId = catalog.catalogId ?? basicCatalogId;
    for (final (item, text) in [
      (exploreHeroCardItem, 'Lisbon'),
      (contextChipRowItem, 'Rainy'),
      (generatedExperienceCardItem, 'Alfama fado-and-tiles wander'),
      (placeStoryCardItem, 'LX Factory'),
      (transitRoutePreviewItem(), 'LX Factory'),
      (generatedItineraryTimelineItem, 'Rainy Alfama afternoon'),
      (itineraryEditProposalItem, 'Cuts backtracking between Alfama and Baixa'),
      (interactiveGameCardItem, 'Tram 28 Line Crawl'),
      (contextInfoPanelItem, 'Sunday: many small shops close early.'),
      (regenerationActionsItem, 'Make it cheaper'),
      (explorePlaceSearchItem, 'Coffee nearby'),
      (exploreMapSpotlightItem, 'Waterfront stops worth a look'),
      (sectionCardItem, 'Rainy backup plan'),
      (comparisonMatrixItem, 'Mission vs. North Beach tonight'),
      (statStripItem, '2h 30m'),
      (quickBuilderCardItem, 'Dial in your afternoon'),
    ]) {
      final resp = canonicalA2uiEnvelope(
        surfaceId: 'explore-${item.name}',
        catalogId: catId,
        componentsJson: item.exampleData.first(),
      );
      await pumpSurfaceFromA2ui(
        t,
        catalog: catalog,
        response: resp,
        wrap: deps.wrap,
      );
      expect(t.takeException(), isNull);
      expect(find.textContaining(text), findsWidgets);
    }
  });
}

String _norm(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
