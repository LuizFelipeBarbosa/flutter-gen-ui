import 'dart:async';

import 'package:bayhop/directions/directions_controller.dart';
import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/location/location_snapshot.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';

const _dest = DirectionsPlace(
  label: 'Ferry Building',
  subtitle: 'The Embarcadero',
  coordinate: LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
);
const DirectionsTravelMode _walk = DirectionsTravelMode.walk;
const DirectionsTravelMode _drive = DirectionsTravelMode.drive;
const DirectionsTravelMode _transit = DirectionsTravelMode.transit;

void main() {
  Future<void> flush() async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  DirectionsRoute route(DirectionsTravelMode mode) => DirectionsRoute(
    mode: mode,
    durationMinutes: 9,
    distanceMeters: 1800,
    overviewPoints: const [
      LocationCoordinate(latitude: 37.87, longitude: -122.27),
      LocationCoordinate(latitude: 37.7955, longitude: -122.3937),
    ],
  );

  LocationSnapshot availableFix() => LocationSnapshot.available(
    capturedAt: DateTime(2026, 6, 27, 9),
    fix: UserLocationFix(
      coordinate: const LocationCoordinate(latitude: 37.87, longitude: -122.27),
      accuracyMeters: 10,
      timestamp: DateTime(2026, 6, 27, 9),
    ),
    nearestStop: null,
  );

  ({
    ValueNotifier<LocationSnapshot> location,
    Map<DirectionsTravelMode, List<Completer<DirectionsRoute>>> pending,
    FakeDirectionsClient client,
    DirectionsController controller,
    DateTime Function() getNow,
    void Function(DateTime) setNow,
    void Function() completeAll,
  })
  setup({bool withFix = true, bool autoDispose = true}) {
    var now = DateTime.utc(2026, 6, 27, 16);
    final location = ValueNotifier(
      withFix
          ? availableFix()
          : LocationSnapshot.idle(capturedAt: DateTime(2026, 6, 27, 9)),
    );
    final pending = <DirectionsTravelMode, List<Completer<DirectionsRoute>>>{};
    final client = FakeDirectionsClient(
      onFetch: (_, _, mode) {
        final c = Completer<DirectionsRoute>();
        pending.putIfAbsent(mode, () => []).add(c);
        return c.future;
      },
    );
    final controller = DirectionsController(
      location: location,
      client: client,
      currentTime: () => now,
    );
    if (autoDispose) {
      addTearDown(() {
        controller.dispose();
        location.dispose();
      });
    }
    return (
      location: location,
      pending: pending,
      client: client,
      controller: controller,
      getNow: () => now,
      setNow: (t) => now = t,
      completeAll: () {
        for (final m in DirectionsTravelMode.values) {
          for (final c
              in pending.remove(m) ?? const <Completer<DirectionsRoute>>[]) {
            c.complete(route(m));
          }
        }
      },
    );
  }

  group('DirectionsController', () {
    test(
      'open fetches all 3 modes in parallel and selectMode swaps overlay',
      () async {
        final h = setup();
        h.controller.open(_dest);
        expect(
          h.client.requestedModes,
          unorderedEquals(DirectionsTravelMode.values),
        );
        expect(h.controller.value!.selectedMode, _transit);
        expect(h.controller.routeOverlay.value, isNull);

        h.completeAll();
        await flush();
        expect(
          h.controller.routeOverlay.value?.id,
          startsWith('directions:transit'),
        );

        h.controller.selectMode(_drive);
        expect(
          h.controller.routeOverlay.value?.id,
          startsWith('directions:drive'),
        );
        h.controller.selectMode(_walk);
        expect(
          h.controller.routeOverlay.value?.id,
          startsWith('directions:walk'),
        );
        expect(h.client.requestedModes, hasLength(3));
      },
    );

    test('caches routes within TTL and refetches after expiry', () async {
      final h = setup();
      h.controller.open(_dest);
      h.completeAll();
      await flush();

      h.controller
        ..close()
        ..open(_dest);
      await flush();
      expect(h.client.requestedModes, hasLength(3));
      expect(h.controller.routeOverlay.value, isNotNull);

      h.setNow(h.getNow().add(const Duration(minutes: 3)));
      h.controller
        ..close()
        ..open(_dest);
      await flush();
      expect(h.client.requestedModes, hasLength(6));
      expect(
        h.controller.value!.requests[_transit]!.status,
        DirectionsRequestStatus.loading,
      );
    });

    test(
      'close and dispose ignore late completions without throwing',
      () async {
        final h = setup(autoDispose: false);
        h.controller.open(_dest);
        h.controller.close();
        expect(h.controller.value, isNull);
        h.completeAll();
        await flush();
        expect(h.controller.value, isNull);

        h.controller.open(_dest);
        h.controller.dispose();
        h.location.dispose();
        h.completeAll();
        await flush();
      },
    );

    test('failed mode surfaces error and retry recovers', () async {
      final h = setup();
      h.controller.open(_dest);
      h.pending
          .remove(_drive)!
          .single
          .completeError(
            const GoogleDirectionsException('No drive route found'),
          );
      await flush();

      final failed = h.controller.value!.requests[_drive]!;
      expect(failed.status, DirectionsRequestStatus.error);
      expect(failed.message, 'No drive route found');

      unawaited(h.controller.retry(_drive));
      h.pending.remove(_drive)!.single.complete(route(_drive));
      await flush();
      expect(
        h.controller.value!.requests[_drive]!.status,
        DirectionsRequestStatus.loaded,
      );
      expect(h.client.requestedModes, hasLength(4));
    });

    test(
      'waits when no fix is available, then fetches once fix arrives',
      () async {
        final h = setup(withFix: false);
        h.controller.open(_dest);
        expect(h.controller.value!.origin, isNull);
        expect(h.client.requestedModes, isEmpty);

        h.location.value = availableFix();
        await flush();
        expect(h.controller.value!.origin, isNotNull);
        expect(h.client.requestedModes, hasLength(3));
      },
    );
  });
}
