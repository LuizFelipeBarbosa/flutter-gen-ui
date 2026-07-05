import 'package:bayhop/catalog.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  test('buildExploreCatalog registers exactly the expected components', () {
    final basicNames = BasicCatalogItems.asCatalog().items.map(
      (item) => item.name,
    );
    final exploreOnlyNames = buildExploreCatalog().items
        .map((item) => item.name)
        .where((name) => !basicNames.contains(name))
        .toSet();

    expect(exploreOnlyNames, unorderedEquals(const [
      'ExploreHeroCard',
      'ContextChipRow',
      'GeneratedExperienceCard',
      'PlaceStoryCard',
      'TransitRoutePreview',
      'GeneratedItineraryTimeline',
      'InteractiveGameCard',
      'ContextInfoPanel',
      'RegenerationActions',
      'ExplorePlaceSearch',
    ]));
  });

  test('transit catalog remains separate from explore catalog', () {
    final catalog = buildCatalog();
    final itemNames = catalog.items.map((item) => item.name);

    expect(itemNames, isNot(contains('ExploreHeroCard')));
    expect(itemNames, isNot(contains('GeneratedExperienceCard')));
    expect(itemNames, contains('TransitSummary'));
    expect(itemNames, contains('TransitExploreBranch'));
    expect(itemNames, contains('TransitPlaceSearch'));
  });

  test('explore catalog does not include transit handoff components', () {
    final catalog = buildExploreCatalog();
    final itemNames = catalog.items.map((item) => item.name);

    expect(itemNames, isNot(contains('TransitExploreBranch')));
    expect(itemNames, isNot(contains('TransitPlaceSearch')));
  });

  test('ExplorePlaceSearch supports visual layouts', () {
    final schemaJson = explorePlaceSearchItem.dataSchema.toJson();

    expect(schemaJson, contains('layout'));
    expect(schemaJson, contains('carousel'));
    expect(schemaJson, contains('mosaic'));
  });

  test('ExplorePlaceSearch allows eligible Google Maps POI markers', () {
    final schemaJson = explorePlaceSearchItem.dataSchema.toJson();
    final catalogPrompt = _normalizedPrompt(
      buildExploreCatalog().systemPromptFragments.join('\n'),
    );

    expect(schemaJson, contains('Google Map markers'));
    expect(catalogPrompt, contains('coordinate-bearing'));
  });

  test('explore prompts ground unknown facts honestly', () {
    final systemPrompt = _normalizedPrompt(exploreSystemPrompt);
    final catalogPrompt = _normalizedPrompt(
      buildExploreCatalog().systemPromptFragments.join('\n'),
    );

    expect(
      systemPrompt,
      contains('MUST be the literal string "unknown"'),
    );
    expect(catalogPrompt, contains('unknown facts stay "unknown"'));
  });

  test('explore prompts require whyRecommended on GeneratedExperienceCard', () {
    final systemPrompt = _normalizedPrompt(exploreSystemPrompt);
    final catalogPrompt = _normalizedPrompt(
      buildExploreCatalog().systemPromptFragments.join('\n'),
    );

    expect(systemPrompt, contains('should say whyRecommended'));
    expect(
      catalogPrompt,
      contains('Always fill whyRecommended from the supplied context'),
    );
  });

  test('explore prompts forbid auto-saving itinerary stops', () {
    final systemPrompt = _normalizedPrompt(exploreSystemPrompt);
    final catalogPrompt = _normalizedPrompt(
      buildExploreCatalog().systemPromptFragments.join('\n'),
    );

    expect(systemPrompt, contains('Never auto-save'));
    expect(catalogPrompt, contains('Never auto-save'));
  });

  test('explore prompts require placeQuery to include the city name', () {
    final systemPrompt = _normalizedPrompt(exploreSystemPrompt);
    final catalogPrompt = _normalizedPrompt(
      buildExploreCatalog().systemPromptFragments.join('\n'),
    );

    expect(
      systemPrompt,
      contains('gets a placeQuery with the city name included'),
    );
    expect(catalogPrompt, contains('placeQuery always includes the city name'));
  });

  test('explore examples do not include stock image URLs', () {
    final exampleText = [
      for (final item in buildExploreCatalog().items)
        for (final example in item.exampleData) example(),
      exploreSystemPrompt,
    ].join('\n');

    expect(exampleText, isNot(contains('images.unsplash.com')));
    expect(exampleText, isNot(contains('unsplash.com')));
  });
}

String _normalizedPrompt(String prompt) =>
    prompt.replaceAll(RegExp(r'\s+'), ' ').trim();
