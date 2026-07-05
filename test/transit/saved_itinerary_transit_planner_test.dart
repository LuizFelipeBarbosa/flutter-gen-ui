import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/saved_itinerary_transit_planner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SavedItineraryTransitPlanner', () {
    test('plans one saved stop from the current location', () async {
      final client = _FakeTransitRouteClient();
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop(
            'stop-1',
            'Ferry Building',
            latitude: 37.795,
            longitude: -122.393,
          ),
        ],
        currentLocation: const LocationCoordinate(
          latitude: 37.78,
          longitude: -122.41,
        ),
        departureTime: DateTime.parse('2026-06-27T15:00:00Z'),
      );

      expect(plan.status, SavedItineraryTransitPlanStatus.available);
      expect(plan.segments, hasLength(1));
      expect(plan.segments.single.fromName, 'Current location');
      expect(plan.segments.single.toName, 'Ferry Building');
      expect(
        client.requests.single.departureTime.toIso8601String(),
        contains('15:00:00'),
      );
      expect(
        plan.toPromptContext(),
        contains('Current location to Ferry Building'),
      );
    });

    test('serializes ordered journey cards and unavailable notes', () async {
      final client = _FakeTransitRouteClient(
        fare: r'$2.75',
        outcomes: [
          10,
          const GoogleRoutesTransitException('No route'),
        ],
      );
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop(
            'stop-1',
            'Coffee',
            durationMinutes: 20,
            latitude: 37.776,
            longitude: -122.408,
          ),
          _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
          _stop('stop-3', 'Dinner', latitude: 37.789, longitude: -122.39),
        ],
        currentLocation: const LocationCoordinate(
          latitude: 37.78,
          longitude: -122.41,
        ),
        departureTime: DateTime.parse('2026-06-27T10:00:00'),
      );

      const approximateNote =
          'An earlier segment could not be timed, so later departures are '
          'earliest estimates based on the requested departure shown for '
          'each segment.';

      expect(plan.status, SavedItineraryTransitPlanStatus.partial);
      expect(
        plan.toStructuredJson(),
        {
          'status': 'partial',
          'segments': [
            {
              'index': 1,
              'status': 'available',
              'from': 'Current location',
              'to': 'Coffee',
              'requestedDeparture': '2026-06-27 10:00',
              'component': 'TransitJourney',
              'journey': {
                'recommended': true,
                'tag': 'Saved itinerary segment 1',
                'from': 'Current location',
                'to': 'Coffee',
                'depart': '10:00',
                'arrive': '10:10',
                'duration': 10,
                'changes': 0,
                'fare': r'$2.75',
                'crowd': 'Some seats',
                'legs': [
                  {
                    'type': 'ride',
                    'line': 'regional-transit',
                    'from': 'Current location',
                    'to': 'Coffee',
                    'mins': 10,
                  },
                ],
              },
            },
            {
              'index': 2,
              'status': 'unavailable',
              'from': 'Coffee',
              'to': 'Museum',
              'requestedDeparture': '2026-06-27 10:30',
              'component': 'TransitNote',
              'note': 'No route. Do not fabricate times for this segment.',
            },
            {
              'index': 3,
              'status': 'available',
              'from': 'Museum',
              'to': 'Dinner',
              // The failed segment's requested departure (10:30) plus the
              // Museum dwell (60 min): the chain recovers with an earliest
              // estimate instead of starving.
              'requestedDeparture': '2026-06-27 11:30',
              'component': 'TransitJourney',
              'journey': {
                'recommended': false,
                'tag': 'Saved itinerary segment 3',
                'from': 'Museum',
                'to': 'Dinner',
                'depart': '11:30',
                'arrive': '11:40',
                'duration': 10,
                'changes': 0,
                'fare': r'$2.75',
                'crowd': 'Some seats',
                'legs': [
                  {
                    'type': 'ride',
                    'line': 'regional-transit',
                    'from': 'Museum',
                    'to': 'Dinner',
                    'mins': 10,
                  },
                ],
              },
            },
          ],
          'notes': [approximateNote],
        },
      );
    });

    test('propagates stop dwell time across multi-stop routing', () async {
      final client = _FakeTransitRouteClient();
      final planner = SavedItineraryTransitPlanner(client: client);

      await planner.plan(
        stops: [
          _stop(
            'stop-1',
            'Coffee',
            durationMinutes: 30,
            latitude: 37.776,
            longitude: -122.408,
          ),
          _stop(
            'stop-2',
            'Museum',
            latitude: 37.785,
            longitude: -122.401,
          ),
          _stop(
            'stop-3',
            'Dinner',
            latitude: 37.789,
            longitude: -122.39,
          ),
        ],
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(client.requests.map((request) => request.fromName), [
        'Coffee',
        'Museum',
      ]);
      expect(client.requests.map((request) => request.toName), [
        'Museum',
        'Dinner',
      ]);
      expect(
        client.requests[0].departureTime,
        DateTime.parse('2026-06-27T10:30:00Z'),
      );
      expect(
        client.requests[1].departureTime,
        DateTime.parse('2026-06-27T11:40:00Z'),
      );
    });

    test(
      'uses the first stop as the start when current location is missing',
      () async {
        final client = _FakeTransitRouteClient();
        final planner = SavedItineraryTransitPlanner(client: client);

        final plan = await planner.plan(
          stops: [
            _stop('stop-1', 'Coffee', latitude: 37.776, longitude: -122.408),
            _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
          ],
          departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
        );

        expect(plan.status, SavedItineraryTransitPlanStatus.available);
        expect(plan.notes.single, contains('Current location is unavailable'));
        expect(client.requests, hasLength(1));
        expect(client.requests.single.fromName, 'Coffee');
      },
    );

    test('skips missing-coordinate segments with unavailable notes', () async {
      final client = _FakeTransitRouteClient();
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop('stop-1', 'Coffee'),
          _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
        ],
        currentLocation: const LocationCoordinate(
          latitude: 37.78,
          longitude: -122.41,
        ),
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(client.requests, isEmpty);
      expect(plan.status, SavedItineraryTransitPlanStatus.unavailable);
      expect(plan.segments, hasLength(2));
      expect(plan.segments.every((segment) => !segment.available), isTrue);
      expect(
        plan.toPromptContext(),
        contains('Missing coordinates for Coffee'),
      );
      expect(plan.toPromptContext(), contains('do not fabricate'));
    });

    test(
      'recovers timing after missing coordinates with earliest estimates',
      () async {
        final client = _FakeTransitRouteClient();
        final planner = SavedItineraryTransitPlanner(client: client);

        final plan = await planner.plan(
          stops: [
            _stop(
              'stop-1',
              'Coffee',
              latitude: 37.776,
              longitude: -122.408,
            ),
            _stop('stop-2', 'Museum'),
            _stop('stop-3', 'Dinner', latitude: 37.789, longitude: -122.39),
            _stop('stop-4', 'Theater', latitude: 37.792, longitude: -122.4),
          ],
          currentLocation: const LocationCoordinate(
            latitude: 37.78,
            longitude: -122.41,
          ),
          departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
        );

        expect(plan.status, SavedItineraryTransitPlanStatus.partial);
        // Current location -> Coffee, then Dinner -> Theater; the two legs
        // touching the coordinate-less Museum stay unavailable.
        expect(client.requests, hasLength(2));
        expect(client.requests.first.fromName, 'Current location');
        expect(client.requests.last.fromName, 'Dinner');
        expect(plan.segments, hasLength(4));
        expect(plan.segments.last.available, isTrue);
        // Arrival at Coffee 10:10 + 60 dwell = 11:10 baseline stalls through
        // the two untimed legs, + Museum 60 + Dinner 60 dwell = 13:10.
        expect(
          plan.segments.last.requestedDepartureTime,
          DateTime.parse('2026-06-27T13:10:00Z'),
        );
        expect(
          plan.notes.single,
          contains('earliest estimates'),
        );
      },
    );

    test('starts at the first stop when current location is far away',
        () async {
      final client = _FakeTransitRouteClient();
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop(
            'stop-1',
            'Praca da Se',
            latitude: -23.5503,
            longitude: -46.6339,
          ),
          _stop(
            'stop-2',
            'Beco do Batman',
            latitude: -23.5588,
            longitude: -46.6889,
          ),
        ],
        // San Francisco: ~10,000 km from the Sao Paulo itinerary.
        currentLocation: const LocationCoordinate(
          latitude: 37.78,
          longitude: -122.41,
        ),
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(plan.status, SavedItineraryTransitPlanStatus.available);
      expect(client.requests, hasLength(1));
      expect(client.requests.single.fromName, 'Praca da Se');
      expect(client.requests.single.toName, 'Beco do Batman');
      expect(
        plan.notes.single,
        contains('the plan starts at the first saved stop'),
      );
    });

    test('returns unavailable notes for planner failures', () async {
      final client = _FakeTransitRouteClient(
        error: const GoogleRoutesTransitException('Google Routes failed'),
      );
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop('stop-1', 'Coffee', latitude: 37.776, longitude: -122.408),
          _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
        ],
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(plan.status, SavedItineraryTransitPlanStatus.unavailable);
      expect(plan.segments.single.note, contains('Google Routes failed'));
      expect(plan.segments.single.note, contains('Do not fabricate times'));
    });

    test('returns unavailable notes for unexpected planner failures', () async {
      final client = _FakeTransitRouteClient(error: StateError('boom'));
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop('stop-1', 'Coffee', latitude: 37.776, longitude: -122.408),
          _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
        ],
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(plan.status, SavedItineraryTransitPlanStatus.unavailable);
      expect(
        plan.segments.single.note,
        contains('Transit planner request failed unexpectedly'),
      );
      expect(plan.segments.single.note, contains('Do not fabricate times'));
    });

    test('marks zero-duration planner responses unavailable', () async {
      final client = _FakeTransitRouteClient(durationMinutes: 0);
      final planner = SavedItineraryTransitPlanner(client: client);

      final plan = await planner.plan(
        stops: [
          _stop('stop-1', 'Coffee', latitude: 37.776, longitude: -122.408),
          _stop('stop-2', 'Museum', latitude: 37.785, longitude: -122.401),
        ],
        departureTime: DateTime.parse('2026-06-27T10:00:00Z'),
      );

      expect(plan.status, SavedItineraryTransitPlanStatus.unavailable);
      expect(plan.hasAvailableSegments, isFalse);
      expect(plan.segments.single.note, contains('no usable transit times'));
      expect(plan.toPromptContext(), contains('do not fabricate'));
    });
  });
}

ItineraryStop _stop(
  String id,
  String title, {
  int durationMinutes = 60,
  double? latitude,
  double? longitude,
}) {
  return ItineraryStop(
    localId: id,
    title: title,
    durationMinutes: durationMinutes,
    latitude: latitude,
    longitude: longitude,
  );
}

class _FakeTransitRouteClient implements TransitRouteClient {
  _FakeTransitRouteClient({
    this.error,
    this.durationMinutes = 10,
    this.fare = '',
    List<Object>? outcomes,
  }) : outcomes = outcomes ?? const [];

  final Object? error;
  final int durationMinutes;
  final String fare;
  final List<Object> outcomes;
  final List<_TransitRequest> requests = [];

  @override
  Future<GoogleRoutesTransitJourney> fetchBestRoute({
    required LocationCoordinate origin,
    required LocationCoordinate destination,
    DateTime? departureTime,
    String originName = 'Origin',
    String destinationName = 'Destination',
    TransitRoutingPreference? routingPreference,
  }) async {
    final requestDeparture =
        departureTime ?? DateTime.parse('2026-06-27T10:00:00Z');
    final requestIndex = requests.length;
    requests.add(
      _TransitRequest(
        fromName: originName,
        toName: destinationName,
        departureTime: requestDeparture,
      ),
    );
    final error = this.error;
    if (error != null) _throwClientError(error);
    final outcome = requestIndex < outcomes.length
        ? outcomes[requestIndex]
        : null;
    if (outcome != null && outcome is! int) _throwClientError(outcome);
    final requestDuration = outcome is int ? outcome : durationMinutes;
    final arrivalTime = requestDeparture.add(
      Duration(minutes: requestDuration),
    );

    return GoogleRoutesTransitJourney(
      from: originName,
      to: destinationName,
      departClock: _clock(requestDeparture),
      arriveClock: _clock(arrivalTime),
      durationMinutes: requestDuration,
      changes: 0,
      fare: fare,
      legs: [
        GoogleRoutesTransitLeg.ride(
          durationMinutes: requestDuration,
          lineId: 'regional-transit',
          from: originName,
          to: destinationName,
        ),
      ],
      departureDateTime: requestDeparture,
      arrivalDateTime: arrivalTime,
    );
  }

  @override
  void close() {}
}

Never _throwClientError(Object error) {
  if (error is Exception) throw error;
  if (error is Error) throw error;
  throw StateError('Unsupported fake client error: $error');
}

class _TransitRequest {
  const _TransitRequest({
    required this.fromName,
    required this.toName,
    required this.departureTime,
  });

  final String fromName;
  final String toName;
  final DateTime departureTime;
}

String _clock(DateTime value) {
  return '${value.hour}:${value.minute.toString().padLeft(2, '0')}';
}
