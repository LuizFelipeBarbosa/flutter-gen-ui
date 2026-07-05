import 'dart:async';

import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

const _ferryBuilding = DirectionsPlace(
  label: 'Ferry Building',
  subtitle: 'The Embarcadero',
  coordinate: LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
);

void main() {
  group('DirectionsController', () {
    test(
      'open fetches all three modes in parallel, transit selected first',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.controller.open(_ferryBuilding);

        expect(
          harness.client.requested,
          containsAll(DirectionsTravelMode.values),
        );
        expect(harness.client.requested, hasLength(3));

        final state = harness.controller.value!;
        expect(state.selectedMode, DirectionsTravelMode.transit);
        expect(state.origin, isNotNull);
        for (final mode in DirectionsTravelMode.values) {
          expect(state.requests[mode]!.status, DirectionsRequestStatus.loading);
        }
        expect(harness.controller.routeOverlay.value, isNull);

        harness.client.complete(DirectionsTravelMode.transit, _route(transit));
        await _flush();

        final loaded = harness.controller.value!;
        expect(
          loaded.requests[transit]!.status,
          DirectionsRequestStatus.loaded,
        );
        expect(
          harness.controller.routeOverlay.value?.id,
          startsWith('directions:transit'),
        );
      },
    );

    test(
      'selectMode swaps the overlay from loaded state without refetching',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.controller.open(_ferryBuilding);
        harness.client
          ..complete(walk, _route(walk))
          ..complete(drive, _route(drive))
          ..complete(transit, _route(transit));
        await _flush();

        harness.controller.selectMode(drive);
        expect(
          harness.controller.routeOverlay.value?.id,
          startsWith('directions:drive'),
        );

        harness.controller.selectMode(walk);
        expect(
          harness.controller.routeOverlay.value?.id,
          startsWith('directions:walk'),
        );
        expect(harness.client.requested, hasLength(3));
      },
    );

    test(
      're-opening the same destination serves routes from the cache',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.controller.open(_ferryBuilding);
        harness.client
          ..complete(walk, _route(walk))
          ..complete(drive, _route(drive))
          ..complete(transit, _route(transit));
        await _flush();

        harness.controller
          ..close()
          ..open(_ferryBuilding);
        await _flush();

        expect(harness.client.requested, hasLength(3));
        expect(
          harness.controller.value!.requests[transit]!.status,
          DirectionsRequestStatus.loaded,
        );
        expect(harness.controller.routeOverlay.value, isNotNull);
      },
    );

    test(
      're-opening after the cache TTL expires refetches every mode',
      () async {
        final harness = _Harness();
        addTearDown(harness.dispose);

        harness.controller.open(_ferryBuilding);
        harness.client
          ..complete(walk, _route(walk))
          ..complete(drive, _route(drive))
          ..complete(transit, _route(transit));
        await _flush();

        harness.now = harness.now.add(const Duration(minutes: 3));
        harness.controller
          ..close()
          ..open(_ferryBuilding);
        await _flush();

        expect(harness.client.requested, hasLength(6));
        expect(
          harness.controller.value!.requests[transit]!.status,
          DirectionsRequestStatus.loading,
        );
      },
    );

    test('close drops the session and ignores late results', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      harness.controller.open(_ferryBuilding);
      harness.controller.close();

      expect(harness.controller.value, isNull);
      expect(harness.controller.routeOverlay.value, isNull);

      harness.client.complete(transit, _route(transit));
      await _flush();

      expect(harness.controller.value, isNull);
      expect(harness.controller.routeOverlay.value, isNull);
    });

    test('a failed mode surfaces its message and can be retried', () async {
      final harness = _Harness();
      addTearDown(harness.dispose);

      harness.controller.open(_ferryBuilding);
      harness.client.fail(
        drive,
        const GoogleDirectionsException('No drive route found'),
      );
      await _flush();

      final failed = harness.controller.value!.requests[drive]!;
      expect(failed.status, DirectionsRequestStatus.error);
      expect(failed.message, 'No drive route found');

      unawaited(harness.controller.retry(drive));
      expect(
        harness.controller.value!.requests[drive]!.status,
        DirectionsRequestStatus.loading,
      );
      harness.client.complete(drive, _route(drive));
      await _flush();

      expect(
        harness.controller.value!.requests[drive]!.status,
        DirectionsRequestStatus.loaded,
      );
      expect(harness.client.requested, hasLength(4));
    });

    test(
      'opening without a fix waits, then starts once a fix arrives',
      () async {
        final harness = _Harness(withFix: false);
        addTearDown(harness.dispose);

        harness.controller.open(_ferryBuilding);

        expect(harness.controller.value!.origin, isNull);
        expect(harness.controller.value!.requests, isEmpty);
        expect(harness.client.requested, isEmpty);

        harness.location.value = _availableSnapshot();
        await _flush();

        expect(harness.controller.value!.origin, isNotNull);
        expect(harness.client.requested, hasLength(3));
      },
    );
  });
}

const DirectionsTravelMode walk = DirectionsTravelMode.walk;
const DirectionsTravelMode drive = DirectionsTravelMode.drive;
const DirectionsTravelMode transit = DirectionsTravelMode.transit;

Future<void> _flush() async {
  for (var i = 0; i < 10; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

LocationSnapshot _availableSnapshot() {
  return LocationSnapshot.available(
    capturedAt: DateTime(2026, 6, 27, 9),
    fix: UserLocationFix(
      coordinate: const LocationCoordinate(
        latitude: 37.87,
        longitude: -122.27,
      ),
      accuracyMeters: 10,
      timestamp: DateTime(2026, 6, 27, 9),
    ),
    nearestStop: null,
  );
}

DirectionsRoute _route(DirectionsTravelMode mode) {
  return DirectionsRoute(
    mode: mode,
    durationMinutes: 9,
    distanceMeters: 1800,
    overviewPoints: const [
      LocationCoordinate(latitude: 37.87, longitude: -122.27),
      LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
    ],
  );
}

class _Harness {
  _Harness({bool withFix = true})
    : location = ValueNotifier(
        withFix
            ? _availableSnapshot()
            : LocationSnapshot.idle(capturedAt: DateTime(2026, 6, 27, 9)),
      ) {
    controller = DirectionsController(
      location: location,
      client: client,
      currentTime: () => now,
    );
  }

  final ValueNotifier<LocationSnapshot> location;
  final client = _FakeDirectionsClient();
  late final DirectionsController controller;
  DateTime now = DateTime.utc(2026, 6, 27, 16);

  void dispose() {
    controller.dispose();
    location.dispose();
  }
}

class _FakeDirectionsClient implements DirectionsClient {
  final requested = <DirectionsTravelMode>[];
  final _pending = <DirectionsTravelMode, List<Completer<DirectionsRoute>>>{};

  void complete(DirectionsTravelMode mode, DirectionsRoute route) {
    final completers = _pending.remove(mode) ?? const [];
    for (final completer in completers) {
      completer.complete(route);
    }
  }

  void fail(DirectionsTravelMode mode, Exception error) {
    final completers = _pending.remove(mode) ?? const [];
    for (final completer in completers) {
      completer.completeError(error);
    }
  }

  @override
  Future<DirectionsRoute> fetchRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    required DirectionsTravelMode mode,
    DateTime? departureTime,
  }) {
    requested.add(mode);
    final completer = Completer<DirectionsRoute>();
    _pending.putIfAbsent(mode, () => []).add(completer);
    return completer.future;
  }

  @override
  void close() {}
}
