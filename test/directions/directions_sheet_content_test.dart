import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/directions_sheet_content.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

typedef _M = DirectionsTravelMode;
typedef _S = DirectionsRequestState;

const _o = LocationCoordinate(latitude: 37.87, longitude: -122.27);
const _d = LocationCoordinate(latitude: 37.7955, longitude: -122.3937);
const _bk = LocationCoordinate(latitude: 37.871, longitude: -122.268);
const _em = LocationCoordinate(latitude: 37.793, longitude: -122.397);
const _place = DirectionsPlace(
  label: 'Ferry Building',
  subtitle: 'The Embarcadero',
  coordinate: _d,
);
const _transit = DirectionsRoute(
  mode: _M.transit,
  durationMinutes: 26,
  distanceMeters: 18500,
  fare: r'$4.20',
  overviewPoints: [_o, _d],
  steps: [
    DirectionsRouteStep(
      travelMode: 'WALK',
      durationMinutes: 5,
      points: [_o, _bk],
    ),
    DirectionsRouteStep(
      travelMode: 'TRANSIT',
      durationMinutes: 20,
      transitLineId: 'bart-red',
      departureStopName: 'Downtown Berkeley',
      arrivalStopName: 'Embarcadero',
      departureStopLocation: _bk,
      arrivalStopLocation: _em,
      points: [_bk, _em],
    ),
  ],
);

DateTime _noon() => DateTime(2026, 6, 27, 12);
ValueKey<String> _k(String id) => ValueKey('directions-$id');

Future<void> _tap(WidgetTester t, String id) async {
  await t.tap(find.byKey(_k(id)));
  await t.pump();
}

void main() {
  testWidgets('sheet states: load, ask, chips, legs, retry, close, no-fix', (
    t,
  ) async {
    final fix = UserLocationFix(
      coordinate: _o,
      accuracyMeters: 10,
      timestamp: _noon(),
    );
    final loc = ValueNotifier(
      LocationSnapshot.available(
        capturedAt: _noon(),
        fix: fix,
        nearestStop: null,
      ),
    );
    final client = FakeDirectionsClient();
    final c = DirectionsController(
      location: loc,
      client: client,
      currentTime: _noon,
    );
    addTearDown(() {
      c.dispose();
      loc.dispose();
    });
    var locReqs = 0;

    Future<void> pump([ValueChanged<String>? onAsk]) async {
      final w = DirectionsSheetContent(
        controller: c,
        onClose: c.close,
        onAskAbout: onAsk,
        onRequestLocation: () async => locReqs++,
        currentTime: _noon,
      );
      await pumpApp(t, SingleChildScrollView(child: w));
      await t.pump();
    }

    Future<void> set(DirectionsState s) async {
      c.value = s;
      await t.pump();
    }

    c.value = _st({for (final m in _M.values) m: const _S.loading()});
    await pump();
    expect(find.text('Ferry Building'), findsOneWidget);
    expect(find.text('The Embarcadero'), findsOneWidget);
    expect(find.byType(BayHopSkeletonBar), findsWidgets);

    await set(_st({}));
    expect(find.byKey(_k('ask-bayhop')), findsNothing);
    String? captured;
    await pump((l) => captured = l);
    expect(find.byKey(_k('ask-bayhop')), findsOneWidget);
    expect(find.text('Explore this place'), findsOneWidget);
    await _tap(t, 'ask-bayhop');
    expect(captured, 'Ferry Building');

    await set(
      _st(
        {
          _M.walk: _ok(_M.walk, 25),
          _M.drive: _ok(_M.drive, 8),
          _M.transit: _ok(_M.transit, 14),
        },
        mode: _M.drive,
      ),
    );
    for (final s in ['8 min', '25 m', '14 m']) {
      expect(find.text(s), findsOneWidget);
    }
    expect(find.textContaining('arrive 12:08'), findsOneWidget);
    expect(find.textContaining('1.8 km'), findsOneWidget);

    await set(_st({_M.transit: const _S.loaded(_transit)}));
    expect(find.textContaining(r'$4.20'), findsOneWidget);
    expect(find.text('Walk'), findsOneWidget);
    expect(find.text('Downtown Berkeley → Embarcadero'), findsOneWidget);

    await set(_st({_M.transit: const _S.error('No transit route found')}));
    expect(find.text('No transit route found'), findsOneWidget);
    await _tap(t, 'retry-button');
    expect(client.requestedModes, [_M.transit]);

    await set(_st({_M.transit: _ok(_M.transit, 14)}));
    await _tap(t, 'close-button');
    expect(c.value, isNull);
    expect(find.text('Ferry Building'), findsNothing);

    await set(
      const DirectionsState(
        destination: _place,
        selectedMode: _M.transit,
        requests: {},
      ),
    );
    expect(find.textContaining('Share it to see'), findsOneWidget);
    await _tap(t, 'enable-location');
    expect(locReqs, 1);
  });
}

DirectionsState _st(Map<_M, _S> reqs, {_M mode = _M.transit}) =>
    DirectionsState(
      destination: _place,
      selectedMode: mode,
      origin: _o,
      requests: reqs,
    );

_S _ok(_M m, int min) => _S.loaded(
  DirectionsRoute(
    mode: m,
    durationMinutes: min,
    distanceMeters: 1800,
    overviewPoints: const [_o, _d],
  ),
);
