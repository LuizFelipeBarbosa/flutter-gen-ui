import 'package:bayhop/location/location.dart';
import 'package:bayhop/location/map_spotlight_widget.dart';
import 'package:bayhop/places/places.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

PlaceResult _pr(String id, String name, double lat, double lng) =>
    PlaceResult(id: id, displayName: name, latitude: lat, longitude: lng);

MapSpotlightPin _pin(String label, String q) =>
    MapSpotlightPin(label: label, placeQuery: q);

double _op(WidgetTester t, int i) {
  final row = find.byKey(ValueKey('map-spotlight-pin-$i'));
  final w = find.descendant(of: row, matching: find.byType(Opacity));
  return t.widget<Opacity>(w).opacity;
}

void main() {
  Future<
    ({MapPlaceOverlayController ov, MapFocusController f, FakePlacesClient c})
  >
  pump(
    WidgetTester t,
    Map<String, List<PlaceResult>?> res,
    List<MapSpotlightPin> pins,
  ) async {
    final c = FakePlacesClient(
      onSearchText: (q) async => res.containsKey(q) && res[q] == null
          ? throw StateError('fail')
          : (res[q] ?? const []),
    );
    final ov = MapPlaceOverlayController();
    final f = MapFocusController();
    addTearDown(() {
      c.close();
      ov.dispose();
      f.dispose();
    });

    await pumpApp(
      t,
      MapFocusScope(
        controller: f,
        child: MapPlaceOverlayScope(
          controller: ov,
          child: MapSpotlight(title: 'Map picks', pins: pins, client: c),
        ),
      ),
    );
    await t.pumpAndSettle();
    return (ov: ov, f: f, c: c);
  }

  testWidgets('resolved, unresolved/throwing, and mixed spotlight pins', (
    t,
  ) async {
    final h0 = await pump(
      t,
      {
        'Ferry, SF': [_pr('f', 'Ferry Building', 37.7955, -122.3937)],
        'Expo, SF': [_pr('e', 'Exploratorium', 37.8008, -122.3989)],
      },
      [_pin('Ferry stop', 'Ferry, SF'), _pin('Science stop', 'Expo, SF')],
    );
    final m = h0.ov.modelAnnotationMarkers;
    expect(
      m.map((e) => e.kind),
      everyElement(MapPlaceMarkerKind.modelAnnotation),
    );
    expect(m.map((e) => e.label), ['Ferry stop', 'Science stop']);
    final c0 = m.first.coordinate;
    expect((c0.latitude, c0.longitude), (37.7955, -122.3937));
    final f = h0.f.value!;
    expect(f.target.latitude, closeTo(37.79815, 1e-6));
    expect(f.target.longitude, closeTo(-122.3963, 1e-6));
    expect(f.zoom, 13);
    await t.pump();
    expect((h0.f.value?.id, h0.c.queries.length), (f.id, 2));

    final h1 = await pump(
      t,
      {'Missing': const [], 'Broken': null},
      [_pin('Missing Place', 'Missing'), _pin('Broken Place', 'Broken')],
    );
    expect(
      (t.takeException(), h1.ov.modelAnnotationMarkers.isEmpty, h1.f.value),
      (null, true, null),
    );
    for (final s in ['Missing Place', 'Broken Place']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.text('Not found on map'), findsNWidgets(2));
    expect((_op(t, 0), _op(t, 1)), (0.55, 0.55));

    final h2 = await pump(
      t,
      {
        'Found': [_pr('ok', 'Unused', 38.7139, -9.1335)],
        'Missing': const [],
        'Invalid': [_pr('bad', 'Invalid', 95, -9.14)],
      },
      [
        _pin('Model-authored label', 'Found'),
        _pin('Missing Place', 'Missing'),
        _pin('Invalid Place', 'Invalid'),
      ],
    );
    expect(h2.ov.modelAnnotationMarkers.map((e) => e.label), [
      'Model-authored label',
    ]);
    for (final s in [
      'Model-authored label',
      'Missing Place',
      'Invalid Place',
    ]) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.text('Not found on map'), findsNWidgets(2));
    expect((_op(t, 0), _op(t, 1), _op(t, 2)), (1.0, 0.55, 0.55));
  });
}
