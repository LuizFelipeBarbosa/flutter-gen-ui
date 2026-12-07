import 'package:bayhop/explore/explore_transit_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/explore/itinerary_scope.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

void main() {
  testWidgets('TransitRoutePreview defaults, grounding, nav', (t) async {
    await _pump(t, _route('def', modes: const ['bus', 'walk']));
    _has('Home|Ferry|Estimated|Bus|Walk');
    expect(find.textContaining('Unknown'), findsNothing);
    expect(
      find.text('Tap Start navigation for live timing and fare.'),
      findsOneWidget,
    );

    final err = FakeTransitRouteClient(
      onFetch: (_, _, _, _, _) async =>
          throw const GoogleRoutesTransitException('down'),
    );
    await _pump(t, _route('err', q: 'Ferry SF', rc: err), pumps: 2);
    _has('Estimated');
    expect(find.textContaining('Unknown'), findsNothing);

    String? act;
    Map<String, Object?>? ctx;
    final live = _route(
      'live',
      q: 'Ferry SF',
      rc: FakeTransitRouteClient(),
      onAction: (n, c) => (act, ctx) = (n, c),
    );
    await _pump(t, live, pumps: 2);
    _has(r'Live|Travel time: 12 min|Transfers: No transfers|Fare: $2.75');

    await t.tap(find.text('Start navigation'));
    final c = ctx!;
    expect(
      (act, c['originLabel'], c['destinationLabel']),
      ('start_navigation', 'Home', 'Ferry'),
    );
    expect(
      (c['destinationQuery'], c['latitude'], c['longitude']),
      ('Ferry SF', 37.7955, -122.3937),
    );
    expect(c['place'], isA<Map<String, Object?>>());
  });

  testWidgets('GeneratedItineraryTimeline stops, photo, actions', (t) async {
    final ev = <(String, Map<String, Object?>)>[];
    final client = FakePlacesClient(
      onSearchText: (q) async => q == 'Namu Oak' ? const [_namu] : const [],
    );
    final tl = GeneratedItineraryTimeline(
      title: 'Oakland',
      stops: _stops,
      placesClient: client,
      onAction: (n, c) => ev.add((n, c)),
    );
    await _pump(t, tl, pumps: 3);
    _has('Oakland|1|transit: BART 12 min');
    expect(find.text('transit: Unknown'), findsNothing);
    expect(find.byIcon(PhosphorIconsFill.forkKnife), findsOneWidget);
    expect(find.byIcon(PhosphorIconsFill.coffee), findsOneWidget);
    final img = t.widget<Image>(find.byType(Image)).image as ResizeImage;
    expect((img.imageProvider as NetworkImage).url, contains('/media'));

    await t.tap(find.byIcon(PhosphorIconsBold.plus).first);
    await t.tap(find.text('Add all stops'));
    await t.tap(find.text('Start navigation'));
    expect(ev.map((e) => e.$1), [
      'add_itinerary_stop',
      'add_itinerary_stops',
      'start_navigation',
    ]);
    final s = ItineraryStop.fromAction(ev[0].$2, localId: 'x');
    expect(
      (s.title, s.category, s.durationMinutes),
      ('Ferry ride', 'Transit', 20),
    );
    expect((ev[1].$2['stops']! as List).length, 3);
    expect(ev[2].$2['title'], 'Oakland');
    expect((ev[2].$2['stops']! as List).length, 3);

    final ctrl = ItineraryController()
      ..addStop(const ItineraryStop(localId: 's', title: 'Ferry ride'));
    addTearDown(ctrl.dispose);
    const saved = GeneratedItineraryTimeline(
      title: 'Oakland',
      stops: _stops,
      onAction: _noop,
    );
    await _pump(t, ItineraryScope(controller: ctrl, child: saved));
    expect(find.byIcon(PhosphorIconsBold.check), findsOneWidget);
    expect(find.byIcon(PhosphorIconsBold.plus), findsNWidgets(2));
  });
}

void _noop(String _, Map<String, Object?> _) {}

TransitRoutePreview _route(
  String key, {
  String? q,
  List<String> modes = const [],
  TransitRouteClient? rc,
  void Function(String, Map<String, Object?>) onAction = _noop,
}) => TransitRoutePreview(
  key: ValueKey(key),
  originLabel: 'Home',
  destinationLabel: 'Ferry',
  destinationQuery: q,
  modes: modes,
  routeClient: rc,
  onAction: onAction,
  placesClient: q == null ? null : FakePlacesClient(results: const [_ferry]),
  originProvider: () =>
      const LocationCoordinate(latitude: 37.77, longitude: -122.41),
  now: testNow,
);

Future<void> _pump(WidgetTester t, Widget w, {int pumps = 1}) async {
  await pumpApp(t, SingleChildScrollView(child: w));
  for (var i = 0; i < pumps; i++) {
    await t.pump();
  }
}

void _has(String pipe) {
  for (final s in pipe.split('|')) {
    expect(find.text(s), findsOneWidget);
  }
}

const _ferry = PlaceResult(
  id: 'f',
  displayName: 'Ferry',
  formattedAddress: '1 Ferry',
  latitude: 37.7955,
  longitude: -122.3937,
);
const _namu = PlaceResult(
  id: 'n',
  displayName: 'Namu',
  formattedAddress: '345 14th St',
  latitude: 37.803,
  longitude: -122.271,
  photos: [PlacePhoto(name: 'places/n/photos/1')],
);
const _stops = [
  GeneratedItineraryStop(
    title: 'Ferry ride',
    category: 'Transit',
    durationMinutes: 20,
  ),
  GeneratedItineraryStop(
    title: 'Namu',
    category: 'Food',
    durationMinutes: 45,
    kind: GeneratedItineraryStopKind.food,
    transitLegLabel: 'BART 12 min',
    placeQuery: 'Namu Oak',
  ),
  GeneratedItineraryStop(
    title: 'Blue Bottle',
    category: 'Coffee',
    durationMinutes: 25,
    kind: GeneratedItineraryStopKind.rest,
  ),
];
