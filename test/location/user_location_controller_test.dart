import 'dart:async';

import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/user_location_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import '../support/fakes.dart';

void main() {
  Future<void> flush() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  Position pos({double lat = 37.87, double heading = 0, double speed = 0}) =>
      Position(
        latitude: lat,
        longitude: -122.27,
        timestamp: DateTime.parse('2026-06-27T16:00:00Z'),
        accuracy: 12,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: heading,
        headingAccuracy: 0,
        speed: speed,
        speedAccuracy: 0,
      );

  group('UserLocationController', () {
    test(
      'startTracking streams fixes, deduplicates calls, and stop/dispose cancel',
      () async {
        var streams = 0;
        var cancels = 0;
        late StreamController<Position> streamCtrl;
        final gateway = FakeLocationGateway(
          onStream: () {
            streams++;
            streamCtrl = StreamController<Position>(onCancel: () => cancels++);
            return streamCtrl.stream;
          },
        );
        final c = UserLocationController(gateway: gateway, now: testNow);

        await c.startTracking();
        await c.startTracking();
        expect(c.isTracking, isTrue);
        expect(streams, 1);

        streamCtrl.add(pos(heading: 45, speed: 2.5));
        await flush();
        expect(c.value.status, LocationSnapshotStatus.available);
        expect(c.value.fix?.headingDegrees, 45);
        expect(c.value.fix?.speedMetersPerSecond, 2.5);

        // refresh is a no-op while streaming fixes
        final statuses = <LocationSnapshotStatus>[];
        c.addListener(() => statuses.add(c.value.status));
        await c.refresh();
        expect(statuses, isEmpty);

        c.stopTracking();
        await flush();
        expect(c.isTracking, isFalse);
        expect(cancels, 1);

        await c.startTracking();
        c.dispose();
        expect(cancels, 2);
      },
    );

    test('preflight handles disabled services and permanent denial', () async {
      var streams = 0;
      final disabled = UserLocationController(
        gateway: FakeLocationGateway(
          serviceEnabled: false,
          onStream: () {
            streams++;
            return const Stream.empty();
          },
        ),
        now: testNow,
      );
      addTearDown(disabled.dispose);
      await disabled.startTracking();
      expect(disabled.isTracking, isFalse);
      expect(streams, 0);
      expect(disabled.value.status, LocationSnapshotStatus.serviceDisabled);

      final denied = UserLocationController(
        gateway: FakeLocationGateway(
          permission: LocationPermission.deniedForever,
        ),
        now: testNow,
      );
      addTearDown(denied.dispose);
      await denied.startTracking();
      expect(denied.isTracking, isFalse);
      expect(
        denied.value.status,
        LocationSnapshotStatus.permissionDeniedForever,
      );
    });

    test(
      'stream errors stop on serviceDisabled and keep fix on transient errors',
      () async {
        late StreamController<Position> sc;
        final c = UserLocationController(
          gateway: FakeLocationGateway(
            onStream: () => (sc = StreamController<Position>()).stream,
          ),
          now: testNow,
        );
        addTearDown(c.dispose);

        await c.startTracking();
        sc.addError(TimeoutException('blip'));
        await flush();
        expect(c.value.status, LocationSnapshotStatus.unavailable);

        sc.add(pos());
        await flush();
        sc.addError(TimeoutException('blip 2'));
        await flush();
        expect(c.value.status, LocationSnapshotStatus.available);

        sc.addError(const LocationServiceDisabledException());
        await flush();
        expect(c.isTracking, isFalse);
        expect(c.value.status, LocationSnapshotStatus.serviceDisabled);
      },
    );

    test(
      'concurrent refresh/start share prompt; stopTracking cancels start',
      () async {
        final permGate = Completer<LocationPermission>();
        var permCalls = 0;
        var streams = 0;
        final gateway = _DeferredPermissionGateway(
          onRequest: () {
            permCalls++;
            return permGate.future;
          },
          onStream: () {
            streams++;
            return Stream.value(pos());
          },
        );
        final c = UserLocationController(gateway: gateway, now: testNow);
        addTearDown(c.dispose);

        unawaited(c.refresh());
        unawaited(c.startTracking());
        await flush();
        expect(permCalls, 1);

        c.stopTracking();
        permGate.complete(LocationPermission.whileInUse);
        await flush();
        expect(c.isTracking, isFalse);
        expect(streams, 0);
        expect(c.value.status, LocationSnapshotStatus.available);
      },
    );

    test(
      'Error in refresh resolves to unavailable instead of stranding locating',
      () async {
        final c = UserLocationController(
          gateway: FakeLocationGateway(
            onGetCurrentPosition: () async => throw StateError('plugin crash'),
          ),
          now: testNow,
        );
        addTearDown(c.dispose);
        await c.refresh();
        expect(c.value.status, LocationSnapshotStatus.unavailable);
      },
    );

    test(
      'stream completion resets isTracking and refresh keeps prior fix',
      () async {
        late StreamController<Position> sc;
        var shouldTimeout = false;
        final c = UserLocationController(
          gateway: FakeLocationGateway(
            onStream: () => (sc = StreamController<Position>()).stream,
            onGetCurrentPosition: () async {
              if (shouldTimeout) throw TimeoutException('timed out');
              return pos();
            },
          ),
          now: testNow,
        );
        addTearDown(c.dispose);

        await c.startTracking();
        expect(c.isTracking, isTrue);
        await sc.close();
        await flush();
        expect(c.isTracking, isFalse);

        await c.refresh();
        expect(c.value.status, LocationSnapshotStatus.available);

        shouldTimeout = true;
        await c.refresh();
        expect(c.value.status, LocationSnapshotStatus.available);
      },
    );
  });
}

class _DeferredPermissionGateway extends FakeLocationGateway {
  _DeferredPermissionGateway({
    required this.onRequest,
    required super.onStream,
  }) : super(permission: LocationPermission.denied);

  final Future<LocationPermission> Function() onRequest;

  @override
  Future<LocationPermission> requestPermission() => onRequest();
}
