import 'dart:convert';

import 'package:bayhop/catalog.dart';
import 'package:bayhop/prompt.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';

typedef _M = Map<String, Object?>;

void main() {
  void hasAll(String src, String list) {
    for (final p in list.split(' | ')) {
      expect(src, contains(p));
    }
  }

  String sch(CatalogItem i) => i.dataSchema.toJson();
  List<String>? req(CatalogItem i) => i.dataSchema.required;

  test('catalog items, rules, prompt, and schemas', () {
    final names = buildCatalog().items.map((i) => i.name);
    expect(names, isNot(contains('TransitSummary')));
    const items =
        'TransitJourney | TransitItinerary | TransitDepartures | '
        'TransitLiveDepartures | TransitExploreBranch | TransitPlaceSearch | '
        'MapSpotlight | TransitAlert | TransitNote | SuggestedFollowUps';
    expect(names, containsAll(items.split(' | ')));
    hasAll(
      transitCatalogRules,
      'at most one SuggestedFollowUps | last component when present | '
      'MapSpotlight | at most one MapSpotlight | '
      'both the place name and its city | line "regional-bus" | '
      'Walk legs are only true foot paths | TransitPlaceSearch | '
      'Google Maps POI markers | valid | coordinates | Always include a | '
      'non-empty query | render exactly one | TransitItinerary component | '
      'every segments entry in order | recompute arrive or duration | '
      'do not render per-segment TransitJourney cards | '
      'render warning TransitNote | Do not estimate fallback | '
      'source "global" | Never add | '
      'lineColor to bart-*, muni-*, or caltrain legs',
    );
    hasAll(
      systemPrompt,
      'Bus connections need type "ride" | bus connections as walk legs | '
      'Walk legs are only true foot paths | '
      'TransitPlaceSearch uses Google Places | Google Map markers | '
      'TransitPlaceSearch must include | non-empty query | '
      'Render exactly one | TransitItinerary | '
      'copy the supplied segments array exactly | '
      'Do not recompute arrive or duration | warning TransitNote cards | '
      'Do not render | TransitItinerary, TransitJourney, or TransitDepartures',
    );
    final spot = sch(transitMapSpotlightItem);
    hasAll(spot, 'placeQuery | focusZoom');
    for (final k in '"lat" | "lng" | "latitude" | "longitude"'.split(' | ')) {
      expect(spot, isNot(contains(k)));
    }
    const jReq =
        'component | from | to | depart | arrive | duration | changes | legs';
    expect(
      req(transitPlaceSearchItem),
      containsAll(['component', 'title', 'query']),
    );
    expect(req(transitJourneyItem), containsAll(jReq.split(' | ')));
    expect(req(transitJourneyItem), isNot(contains('fare')));
    expect(req(transitItineraryItem), containsAll(['component', 'segments']));
    hasAll(
      sch(transitLiveDeparturesItem),
      '"enum":["bart","511","global"] | "lat" | "lng" | "radiusMeters"',
    );
    hasAll(
      sch(transitJourneyItem),
      '"lineColor" | "lineLabel" | "operatorName"',
    );
    expect(sch(transitDeparturesItem), contains('"lineColor"'));
    final raw = jsonDecode(transitLiveDeparturesItem.exampleData[2]()) as List;
    final ex = raw.single as _M;
    expect(
      [ex['component'], ex['source']],
      ['TransitLiveDepartures', 'global'],
    );
  });

  testWidgets('memoization and catalog example rendering', (t) async {
    await t.pumpWidget(Container());
    final bc = t.element(find.byType(Container));
    CatalogItemContext ctx(Object d) => CatalogItemContext(
      data: d,
      id: 'id',
      type: 't',
      buildChild: (_, [_]) => const SizedBox(),
      dispatchEvent: (_) {},
      buildContext: bc,
      dataContext: DataContext(InMemoryDataModel(), DataPath.root),
      getComponent: (_) => null,
      getCatalogItem: (_) => null,
      surfaceId: 's',
      reportError: (_, _) {},
    );
    final j =
        (jsonDecode(transitJourneyItem.exampleData.first()) as List).first
            as _M;
    final d =
        jsonDecode('{"stationName":"Embarcadero","stationAbbr":"EMBR"}') as _M;
    for (final (i, data) in [
      (transitJourneyItem, j),
      (transitLiveDeparturesItem, d),
    ]) {
      final a = i.widgetBuilder(ctx(data));
      expect(identical(a, i.widgetBuilder(ctx(data))), isTrue);
      expect(identical(a, i.widgetBuilder(ctx(_M.of(data)))), isFalse);
    }

    final deps = GenUiTestDependencies();
    addTearDown(deps.dispose);
    final cat = buildCatalog();
    final cid = cat.catalogId ?? basicCatalogId;
    final examples = [
      (transitJourneyItem, 'SFO'),
      (transitItineraryItem, 'Ferry Building'),
      (transitDeparturesItem, 'Embarcadero'),
      (transitLiveDeparturesItem, 'Embarcadero'),
      (transitExploreBranchItem, 'Explore near SFO'),
      (transitPlaceSearchItem, 'Coffee near arrival'),
      (transitMapSpotlightItem, 'Waterfront stops worth a look'),
      (transitAlertItem, '10-minute delays'),
      (transitNoteItem, 'Caltrain and BART'),
      (suggestedFollowUpsItem, '6 pm'),
    ];
    for (final (item, want) in examples) {
      final res = canonicalA2uiEnvelope(
        surfaceId: 't-${item.name}',
        catalogId: cid,
        componentsJson: item.exampleData.first(),
      );
      await pumpSurfaceFromA2ui(
        t,
        catalog: cat,
        response: res,
        wrap: deps.wrap,
      );
      expect(t.takeException(), isNull);
      expect(find.textContaining(want), findsWidgets);
    }
  });
}
