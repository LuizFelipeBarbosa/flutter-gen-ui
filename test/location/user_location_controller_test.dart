import 'dart:async';

import 'package:bayhop/location/location_snapshot.dart';
import 'package:bayhop/location/user_location_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

void main() {
  group('UserLocationController tracking', () {
    test('startTracking streams fixes with heading and speed', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      expect(controller.isTracking, isTrue);

      gateway.emit(_position(heading: 45, speed: 2.5));
      await _flush();

      final snapshot = controller.value;
      expect(snapshot.status, LocationSnapshotStatus.available);
      expect(snapshot.fix?.headingDegrees, 45);
      expect(snapshot.fix?.speedMetersPerSecond, 2.5);

      gateway.emit(_position(latitude: 37.88, heading: 90, speed: 3));
      await _flush();

      expect(controller.value.fix?.coordinate.latitude, 37.88);
      expect(controller.value.fix?.headingDegrees, 90);
    });

    test('a second startTracking is a no-op', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      await controller.startTracking();

      expect(gateway.streamRequests, 1);
    });

    test('stopTracking cancels the stream subscription', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      controller.stopTracking();
      await _flush();

      expect(controller.isTracking, isFalse);
      expect(gateway.cancelCount, 1);
    });

    test('disabled services fail preflight without subscribing', () async {
      final gateway = _FakeLocationGateway(serviceEnabled: false);
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();

      expect(controller.isTracking, isFalse);
      expect(gateway.streamRequests, 0);
      expect(controller.value.status, LocationSnapshotStatus.serviceDisabled);
    });

    test('permanently denied permission fails preflight', () async {
      final gateway = _FakeLocationGateway(
        permission: LocationPermission.deniedForever,
      );
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();

      expect(controller.isTracking, isFalse);
      expect(
        controller.value.status,
        LocationSnapshotStatus.permissionDeniedForever,
      );
    });

    test('a service-disabled stream error stops tracking', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      gateway.emitError(const LocationServiceDisabledException());
      await _flush();

      expect(controller.isTracking, isFalse);
      expect(controller.value.status, LocationSnapshotStatus.serviceDisabled);
    });

    test('a transient stream error keeps the last good fix', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      gateway.emit(_position());
      await _flush();
      gateway.emitError(TimeoutException('gps blip'));
      await _flush();

      expect(controller.value.status, LocationSnapshotStatus.available);
      expect(controller.value.fix, isNotNull);
    });

    test(
      'a transient stream error without a fix reports unavailable',
      () async {
        final gateway = _FakeLocationGateway();
        final controller = _controller(gateway);
        addTearDown(controller.dispose);

        await controller.startTracking();
        gateway.emitError(TimeoutException('gps blip'));
        await _flush();

        expect(controller.value.status, LocationSnapshotStatus.unavailable);
      },
    );

    test('refresh is a no-op while the stream is delivering fixes', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);
      addTearDown(controller.dispose);

      await controller.startTracking();
      gateway.emit(_position());
      await _flush();

      final statuses = <LocationSnapshotStatus>[];
      controller.addListener(() => statuses.add(controller.value.status));

      await controller.refresh();

      expect(statuses, isEmpty);
      expect(controller.value.status, LocationSnapshotStatus.available);
    });

    test(
      'concurrent refresh and startTracking share one permission request',
      () async {
        final gateway = _FakeLocationGateway(
          permission: LocationPermission.denied,
        )..deferPermissionRequests();
        final controller = _controller(gateway);
        addTearDown(controller.dispose);

        unawaited(controller.refresh());
        unawaited(controller.startTracking());
        await _flush();

        expect(gateway.permissionRequests, 1);

        gateway.grantDeferredPermission(LocationPermission.whileInUse);
        await _flush();

        expect(controller.isTracking, isTrue);
        expect(controller.value.status, LocationSnapshotStatus.available);
      },
    );

    test('dispose cancels an active subscription', () async {
      final gateway = _FakeLocationGateway();
      final controller = _controller(gateway);

      await controller.startTracking();
      controller.dispose();

      expect(gateway.cancelCount, 1);
    });
  });
}

UserLocationController _controller(_FakeLocationGateway gateway) {
  return UserLocationController(
    gateway: gateway,
    now: () => DateTime(2026, 6, 27, 9),
  );
}

Future<void> _flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Position _position({
  double latitude = 37.87,
  double longitude = -122.27,
  double heading = 0,
  double speed = 0,
}) {
  return Position(
    latitude: latitude,
    longitude: longitude,
    timestamp: DateTime.parse('2026-06-27T16:00:00Z'),
    accuracy: 12,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: heading,
    headingAccuracy: 0,
    speed: speed,
    speedAccuracy: 0,
  );
}

class _FakeLocationGateway implements UserLocationGateway {
  _FakeLocationGateway({
    this.serviceEnabled = true,
    this.permission = LocationPermission.whileInUse,
  });

  bool serviceEnabled;
  LocationPermission permission;
  int streamRequests = 0;
  int cancelCount = 0;
  int permissionRequests = 0;
  bool _deferPermissionRequests = false;
  Completer<LocationPermission>? _pendingPermissionRequest;
  late StreamController<Position> _streamController;

  void emit(Position position) => _streamController.add(position);

  void emitError(Object error) => _streamController.addError(error);

  /// Makes [requestPermission] hang (like a visible prompt) until
  /// [grantDeferredPermission] resolves it.
  void deferPermissionRequests() => _deferPermissionRequests = true;

  void grantDeferredPermission(LocationPermission result) {
    permission = result;
    _pendingPermissionRequest!.complete(result);
    _pendingPermissionRequest = null;
  }

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() {
    permissionRequests++;
    if (!_deferPermissionRequests) return Future.value(permission);
    _pendingPermissionRequest ??= Completer<LocationPermission>();
    return _pendingPermissionRequest!.future;
  }

  @override
  Future<Position?> getLastKnownPosition() async => null;

  @override
  Future<Position> getCurrentPosition({
    required LocationSettings locationSettings,
  }) async {
    return _position();
  }

  @override
  Stream<Position> getPositionStream({
    required LocationSettings locationSettings,
  }) {
    streamRequests++;
    _streamController = StreamController<Position>(
      onCancel: () => cancelCount++,
    );
    return _streamController.stream;
  }
}
