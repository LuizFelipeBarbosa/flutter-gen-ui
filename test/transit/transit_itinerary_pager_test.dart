import 'dart:convert';

import 'package:bayhop/location/location.dart';
import 'package:bayhop/transit/transit_itinerary_pager.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import '../support/fakes.dart';

typedef _M = Map<String, Object?>;
typedef _Sel = TransitRouteSelection;

void main() {
  void eq(Object? a, Object? b) => expect(a, b);
  void has(String s) => expect(find.text(s), findsOneWidget);
  void hasAll(String pipe) => pipe.split(' | ').forEach(has);
  Finder key(String k) => find.byKey(ValueKey(k));
  Future<List<_Sel>> p1(WidgetTester t, _M seg) => _p(t, {
    'segments': [seg],
  });
  void pt(LocationCoordinate? p, double la, double lo) {
    expect(p?.latitude, closeTo(la, 1e-9));
    expect(p?.longitude, closeTo(lo, 1e-9));
  }

  testWidgets('renders first leg, auto-selects, swipes legs', (t) async {
    final sels = await _p(t, _three());
    hasAll(
      'Saved itinerary | Leg 1 of 3 | Current location → Coffee | '
      r'10:00 → 10:10 | $2.75 | BART Red · 10m',
    );
    for (var i = 0; i < 3; i++) {
      expect(key('itinerary-dot-$i'), findsOneWidget);
    }
    eq(sels.single.journey.to, 'Coffee');
    await _sw(t);
    hasAll('Leg 2 of 3 | Coffee → Museum');
    expect(find.textContaining('No route. Do not fabricate'), findsOneWidget);
    expect(find.byIcon(PhosphorIconsRegular.warning), findsOneWidget);
    eq(sels.length, 1);
    await _sw(t);
    hasAll('Leg 3 of 3 | Museum → Dinner');
    eq([sels.length, sels.last.journey.to], [2, 'Dinner']);
  });

  testWidgets('recommended leg, single-leg, empty, steps', (t) async {
    final sels = await _p(t, _three(2));
    hasAll('Leg 3 of 3 | Museum → Dinner');
    eq(sels.single.journey.to, 'Dinner');
    const oneX = ', "depart":"9:00", "arrive":"9:10", "recommended":true';
    await p1(t, _seg('Home', 'Ferry Building', 'bart-yellow', oneX));
    has('Home → Ferry Building');
    expect(find.textContaining('Leg 1 of'), findsNothing);
    expect(key('itinerary-dot-0'), findsNothing);
    await _p(t, const {'segments': <Object?>[]});
    expect(find.byType(TransitNoteCard), findsOneWidget);
    expect(find.byType(PageView), findsNothing);
    await _p(t, _three());
    expect(find.text('Ride to Coffee'), findsNothing);
    await t.tap(find.byType(TransitStepsToggleHint));
    await t.pumpAndSettle();
    has('Ride to Coffee');
    await _sw(t);
    expect(find.byType(TransitStepsToggleHint), findsNothing);
    await _sw(t);
    has('Ride to Dinner');
  });

  testWidgets('alternatives hop & transit hop coordinates', (t) async {
    final sels = await _p(t, _alts);
    hasAll(
      'Ferry Building → Tartine Bakery | Walk · 52 min | Drive · 14 min | '
      '52 | 11:30 → 12:22 | 4.1 km',
    );
    expect(key('mode-chip-walk-0'), findsOneWidget);
    final drive = key('mode-chip-drive-0');
    expect(drive, findsOneWidget);
    final s = sels.single;
    final j = s.journey;
    eq(
      [s.mode, j.duration, j.depart, j.arrive],
      [TransitRouteMode.walk, 52, '11:30', '12:22'],
    );
    pt(s.origin, 37.79541, -122.39375);
    pt(s.destination, 37.76132, -122.42405);
    await t.tap(drive);
    await t.pumpAndSettle();
    hasAll('14 | 11:30 → 11:44');
    eq([sels.length, sels.last.mode], [2, TransitRouteMode.drive]);
    eq(sels.last.journey.duration, 14);
    await t.tap(drive);
    await t.pumpAndSettle();
    eq(sels.length, 2);
    const sp =
        '{"fromLat":-23.5503, "fromLng":-46.6339, '
        '"toLat":-23.5588, "toLng":-46.6889}';
    final seg = _seg(
      'Praca da Se',
      'Beco do Batman',
      'regional-transit',
      ', "recommended":true',
    );
    final tr = await p1(t, {...seg, ..._json(sp)});
    eq(tr.single.mode, TransitRouteMode.transit);
    pt(tr.single.origin, -23.5503, -46.6339);
    pt(tr.single.destination, -23.5588, -46.6889);
  });
}

_M _json(String s) => jsonDecode(s) as _M;
Future<List<_Sel>> _p(WidgetTester t, _M j) async {
  final sels = <_Sel>[];
  final w = SingleChildScrollView(child: TransitItineraryPager.fromJson(j));
  await pumpApp(
    t,
    TransitRouteSelectionScope(onRouteSelected: sels.add, child: w),
  );
  await t.pump();
  return sels;
}

Future<void> _sw(WidgetTester t) async {
  await t.drag(find.byType(PageView), const Offset(-600, 0));
  await t.pumpAndSettle();
}

_M _seg(String f, String to, String l, [String x = '']) => _json(
  '{"status":"available", "from":"$f", "to":"$to", "journey": '
  '{"recommended":false, "from":"$f", "to":"$to", "depart":"10:00", '
  '"arrive":"10:10", "duration":10, "changes":0, "crowd":"Some seats", '
  '"legs":[{"type":"ride", "line":"$l", "from":"$f", "to":"$to", '
  '"mins":10}]$x}}',
);
_M _three([int r = 0]) {
  final f0 = ', "recommended":${r == 0}, "fare":"\u00242.75"';
  final f2 = ', "depart":"11:30", "arrive":"11:40", "recommended":${r == 2}';
  const unavail =
      '{"status":"unavailable", "from":"Coffee", "to":"Museum", '
      '"note":"No route. Do not fabricate times."}';
  return {
    'segments': [
      _seg('Current location', 'Coffee', 'bart-red', f0),
      _json(unavail),
      _seg('Museum', 'Dinner', 'muni-n', f2),
    ],
  };
}

final _M _alts = _json(
  '{"segments":[{"status":"alternatives", "from":"Ferry Building", '
  '"to":"Tartine Bakery", "fromLat":37.79541, "fromLng":-122.39375, '
  '"toLat":37.76132, "toLng":-122.42405, "note":"No transit route.", '
  '"walk":{"mins":52, "distanceMeters":4100, "depart":"11:30", '
  '"arrive":"12:22"}, "drive":{"mins":14, "distanceMeters":5600, '
  '"depart":"11:30", "arrive":"11:44"}}]}',
);
