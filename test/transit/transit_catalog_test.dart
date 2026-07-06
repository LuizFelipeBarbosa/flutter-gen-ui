import 'dart:convert';

import 'package:bayhop/catalog.dart';
import 'package:bayhop/prompt.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('buildCatalog includes transit components', () {
    final itemNames = buildCatalog().items.map((item) => item.name);

    expect(itemNames, contains('TransitSummary'));
    expect(itemNames, contains('TransitJourney'));
    expect(itemNames, contains('TransitItinerary'));
    expect(itemNames, contains('TransitDepartures'));
    expect(itemNames, contains('TransitLiveDepartures'));
    expect(itemNames, contains('TransitExploreBranch'));
    expect(itemNames, contains('TransitPlaceSearch'));
    expect(itemNames, contains('TransitAlert'));
    expect(itemNames, contains('TransitNote'));
  });

  test('transit instructions keep bus rides separate from walk legs', () {
    expect(transitCatalogRules, contains('line "regional-bus"'));
    expect(transitCatalogRules, contains('Walk legs are only true foot paths'));
    expect(systemPrompt, contains('Bus connections need type "ride"'));
    expect(systemPrompt, contains('bus connections as walk legs'));
    expect(systemPrompt, contains('Walk legs are only true foot paths'));
  });

  test('transit instructions allow eligible Google Places POI markers', () {
    expect(transitCatalogRules, contains('TransitPlaceSearch'));
    expect(transitCatalogRules, contains('Google Maps POI markers'));
    expect(transitCatalogRules, contains('valid'));
    expect(transitCatalogRules, contains('coordinates'));
    expect(systemPrompt, contains('TransitPlaceSearch uses Google Places'));
    expect(systemPrompt, contains('Google Map markers'));
  });

  test('TransitPlaceSearch requires a concrete search query', () {
    final requiredFields = transitPlaceSearchItem.dataSchema.required;

    expect(requiredFields, containsAll(['component', 'title', 'query']));
    expect(transitCatalogRules, contains('Always include a'));
    expect(transitCatalogRules, contains('non-empty query'));
    expect(systemPrompt, contains('TransitPlaceSearch must include'));
    expect(systemPrompt, contains('non-empty query'));
  });

  test('TransitJourney requires arrive while fare remains optional', () {
    final requiredFields = transitJourneyItem.dataSchema.required;

    expect(
      requiredFields,
      containsAll([
        'component',
        'from',
        'to',
        'depart',
        'arrive',
        'duration',
        'changes',
        'legs',
      ]),
    );
    expect(requiredFields, isNot(contains('fare')));
  });

  test('TransitItinerary requires ordered segments', () {
    final requiredFields = transitItineraryItem.dataSchema.required;

    expect(requiredFields, containsAll(['component', 'segments']));
  });

  test('saved-itinerary rules preserve planner-backed segment fields', () {
    expect(systemPrompt, contains('Render exactly one'));
    expect(systemPrompt, contains('TransitItinerary'));
    expect(systemPrompt, contains('copy the supplied segments array exactly'));
    expect(systemPrompt, contains('Do not recompute arrive or duration'));
    expect(transitCatalogRules, contains('render exactly one'));
    expect(transitCatalogRules, contains('TransitItinerary component'));
    expect(transitCatalogRules, contains('every segments entry in order'));
    expect(transitCatalogRules, contains('recompute arrive or duration'));
    expect(
      transitCatalogRules,
      contains('do not render per-segment TransitJourney cards'),
    );
  });

  test('saved-itinerary unavailable segments fall back to warning notes', () {
    expect(systemPrompt, contains('warning TransitNote cards'));
    expect(systemPrompt, contains('Do not render'));
    expect(
      systemPrompt,
      contains('TransitItinerary, TransitJourney, or TransitDepartures'),
    );
    expect(transitCatalogRules, contains('render warning TransitNote'));
    expect(transitCatalogRules, contains('Do not estimate fallback'));
  });

  test(
    'TransitLiveDepartures schema exposes global source and coordinates',
    () {
      final schemaJson = transitLiveDeparturesItem.dataSchema.toJson();

      expect(schemaJson, contains('"enum":["bart","511","global"]'));
      expect(schemaJson, contains('"lat"'));
      expect(schemaJson, contains('"lng"'));
      expect(schemaJson, contains('"radiusMeters"'));
    },
  );

  test(
    'TransitJourney leg schema exposes lineColor, lineLabel, and '
    'operatorName',
    () {
      final schemaJson = transitJourneyItem.dataSchema.toJson();

      expect(schemaJson, contains('"lineColor"'));
      expect(schemaJson, contains('"lineLabel"'));
      expect(schemaJson, contains('"operatorName"'));
    },
  );

  test('TransitDepartures item schema exposes lineColor', () {
    final schemaJson = transitDeparturesItem.dataSchema.toJson();

    expect(schemaJson, contains('"lineColor"'));
  });

  test('transit rules cover global source and regional lineColor guidance', () {
    expect(transitCatalogRules, contains('source "global"'));
    expect(transitCatalogRules, contains('Never add'));
    expect(
      transitCatalogRules,
      contains('lineColor to bart-*, muni-*, or caltrain legs'),
    );
  });

  test('third TransitLiveDepartures example uses source global', () {
    final example =
        jsonDecode(transitLiveDeparturesItem.exampleData[2]()) as List;
    final component = example.single as Map<String, Object?>;

    expect(component['component'], 'TransitLiveDepartures');
    expect(component['source'], 'global');
  });
}
