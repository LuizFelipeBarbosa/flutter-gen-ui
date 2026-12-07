import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('option card photo, fallback, and action metadata', (t) async {
    String? act;
    Map<String, Object?>? ctx;
    await pumpApp(
      t,
      ExplorerOptionCard(
        title: 'Oakland crawl',
        query: 'Plan crawl',
        badge: 'Start',
        placeQuery: 'Swans Oakland',
        imageUrl: 'https://x.test/ignored.jpg',
        client: FakePlacesClient(results: [_photo, _noPhoto]),
        onAction: (n, c) => (act, ctx) = (n, c),
      ),
    );
    await t.pumpAndSettle();
    expect(_netUrl(t), allOf(contains('/media'), contains('maxWidthPx=320')));

    await t.tap(find.text('Oakland crawl'));
    expect(
      (act, ctx?['query'], ctx?['placeQuery']),
      ('explore_option', 'Plan crawl', 'Swans Oakland'),
    );
    expect(ctx?.containsKey('imageUrl'), isFalse);

    await pumpApp(
      t,
      ExplorerOptionCard(
        title: 'No photo',
        query: 'Explore',
        placeQuery: 'None SF',
        imageUrl: 'https://x.test/broad.jpg',
        client: FakePlacesClient(results: [_noPhoto]),
        onAction: _noop,
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(PhosphorIconsRegular.compass), findsOneWidget);
  });

  testWidgets('places layouts, dedupe, photos, cacheWidth', (t) async {
    for (final (layout, w) in const [
      (ExplorePlaceSearchLayout.carousel, 360.0),
      (ExplorePlaceSearchLayout.mosaic, 360.0),
      (ExplorePlaceSearchLayout.mosaic, 760.0),
    ]) {
      final ov = await _search(
        t,
        _dense,
        layout: layout,
        w: w,
        key: (layout, w),
      );
      expect(t.takeException(), isNull);
      expect(find.text('Dense Place'), findsOneWidget);
      expect(ov.searchResultMarkers.map((m) => m.label), [
        'Dense Place',
        'Second',
      ]);
    }

    final ov = await _search(t, _dupes, key: 'dupes');
    expect(t.takeException(), isNull);
    expect(ov.searchResultMarkers.map((m) => m.label), ['Dup Cafe', 'Two']);
    await _search(t, [_photo, _noPhoto], key: 'photos');
    final u = _netUrl(t);
    expect(u, allOf(contains('/media'), contains('maxWidthPx=160')));
    expect(u, contains('maxHeightPx=160'));
    expect(find.text('Photo Place'), findsOneWidget);
    expect(find.text('No Photo Place'), findsOneWidget);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.resetDevicePixelRatio);
    const imgA = ExploreNetworkImage(
      imageUrl: 'https://x.test/t.jpg',
      fallbackIcon: Icons.explore_rounded,
      logicalWidth: 74,
      logicalHeight: 74,
    );
    await pumpApp(t, imgA);
    final sz = t.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect((sz.width, sz.height), (222, null));
    const imgB = ExploreNetworkImage(
      imageUrl: 'https://x.test/t.jpg',
      fallbackIcon: Icons.explore_rounded,
    );
    await pumpApp(t, imgB);
    expect(
      t.widget<Image>(find.byType(Image)).image,
      isNot(isA<ResizeImage>()),
    );
  });

  testWidgets('itinerary add button reflects scope and live adds', (t) async {
    Widget list() => SingleChildScrollView(
      child: ExplorePlaceSearch(
        title: 'Test',
        query: 'test',
        client: FakePlacesClient(results: _stops),
        onAction: _noop,
      ),
    );
    await pumpApp(t, list());
    await t.pumpAndSettle();
    expect(find.byTooltip('Add to itinerary'), findsNWidgets(3));
    expect(find.byTooltip('In itinerary'), findsNothing);
    final ctrl = ItineraryController()
      ..addFromAction({'id': 'view', 'title': 'View Stop'});
    addTearDown(ctrl.dispose);
    await pumpApp(t, ItineraryScope(controller: ctrl, child: list()));
    await t.pumpAndSettle();
    expect(find.byTooltip('Add to itinerary'), findsNWidgets(2));
    expect(find.byTooltip('In itinerary'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsBold.check), findsOneWidget);
    ctrl.addFromAction({'id': 'coffee', 'title': 'Coffee Stop'});
    await t.pumpAndSettle();
    expect(find.byTooltip('In itinerary'), findsNWidgets(2));
  });
}

void _noop(String _, Map<String, Object?> _) {}

String _netUrl(WidgetTester t) =>
    ((t.widget<Image>(find.byType(Image)).image as ResizeImage).imageProvider
            as NetworkImage)
        .url;

Future<MapPlaceOverlayController> _search(
  WidgetTester t,
  List<PlaceResult> results, {
  ExplorePlaceSearchLayout layout = ExplorePlaceSearchLayout.list,
  double w = 360,
  Object? key,
}) async {
  final ov = MapPlaceOverlayController();
  addTearDown(ov.dispose);
  final child = ExplorePlaceSearch(
    key: ValueKey(key),
    title: 'Places',
    query: 'q',
    layout: layout,
    latitude: 37.7749,
    longitude: -122.4194,
    client: FakePlacesClient(results: results),
    onAction: _noop,
  );
  await pumpApp(
    t,
    MapPlaceOverlayScope(
      controller: ov,
      child: SingleChildScrollView(
        child: SizedBox(width: w, child: child),
      ),
    ),
  );
  await t.pumpAndSettle();
  return ov;
}

PlaceResult _p(
  String id,
  String name, [
  double? lat,
  double? lng,
  List<String> types = const ['cafe'],
  List<PlacePhoto> photos = const [],
  String addr = '1 Market St',
]) => PlaceResult(
  id: id,
  displayName: name,
  formattedAddress: addr,
  latitude: lat,
  longitude: lng,
  rating: 4.7,
  userRatingCount: 900,
  priceLevel: 'PRICE_LEVEL_MODERATE',
  openNow: true,
  types: types,
  photos: photos,
);

const _pPhoto = PlacePhoto(
  name: 'places/p/photos/1',
  authorAttributions: [PlacePhotoAttribution(displayName: 'Photog')],
);
final PlaceResult _photo = _p(
  'photo',
  'Photo Place',
  null,
  null,
  const ['tourist_attraction'],
  const [_pPhoto],
);
final PlaceResult _noPhoto = _p('no', 'No Photo Place', null, null, const [
  'park',
]);
final List<PlaceResult> _dense = [
  _p('1', 'Dense Place', 37.775, -122.419, const [
    'tourist_attraction',
    'restaurant',
  ]),
  _p('2', 'Second', 37.776, -122.42, const ['museum']),
  _p('3', 'Unmapped', null, null, const ['point_of_interest']),
];
final List<PlaceResult> _dupes = [
  _p('d1', 'Dup Cafe', 37.775, -122.419),
  _p('d1', 'Dup Cafe New', 37.776, -122.42),
  _p('d2', 'Dup Cafe', 37.777, -122.421),
  _p('two', 'Two', 37.778, -122.422, const ['museum'], const [], '2 Market St'),
];
final List<PlaceResult> _stops = [
  _p('coffee', 'Coffee Stop'),
  _p('view', 'View Stop', null, null, const ['park']),
  _p('museum', 'Museum Stop', null, null, const ['museum']),
];
