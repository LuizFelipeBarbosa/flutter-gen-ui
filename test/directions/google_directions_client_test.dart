import 'dart:convert';

import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _encodedLine = '_p~iF~ps|U_ulLnnqC_mqNvxq`@';

const _origin = LocationCoordinate(latitude: 37.87, longitude: -122.27);
const _destination = LocationCoordinate(latitude: 37.795, longitude: -122.393);

void main() {
  group('GoogleDirectionsClient', () {
    test(
      'drive requests traffic-aware routing and only route-level fields',
      () async {
        late http.Request sentRequest;
        final client = _client((request) {
          sentRequest = request;
          return _basicRoute();
        });

        final route = await client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.drive,
        );

        expect(sentRequest.method, 'POST');
        expect(
          sentRequest.url.toString(),
          'https://routes.test/directions/v2:computeRoutes',
        );
        expect(
          sentRequest.headers['X-Goog-FieldMask'],
          GoogleDirectionsClient.baseFieldMask,
        );
        final body = jsonDecode(sentRequest.body) as Map<String, dynamic>;
        expect(body['travelMode'], 'DRIVE');
        expect(body['routingPreference'], 'TRAFFIC_AWARE');
        expect(body.containsKey('departureTime'), isFalse);

        expect(route.mode, DirectionsTravelMode.drive);
        expect(route.durationMinutes, 9);
        expect(route.distanceMeters, 4200);
        expect(route.overviewPoints, hasLength(3));
        expect(route.overviewPoints.first.latitude, closeTo(38.5, 1e-9));
        expect(route.steps, isEmpty);
        expect(route.fare, isEmpty);
      },
    );

    test('walk requests omit routingPreference and departureTime', () async {
      late http.Request sentRequest;
      final client = _client((request) {
        sentRequest = request;
        return _basicRoute();
      });

      await client.fetchRoute(
        origin: _origin,
        destination: _destination,
        mode: DirectionsTravelMode.walk,
        departureTime: DateTime.utc(2026, 6, 27, 16),
      );

      final body = jsonDecode(sentRequest.body) as Map<String, dynamic>;
      expect(body['travelMode'], 'WALK');
      expect(body.containsKey('routingPreference'), isFalse);
      expect(body.containsKey('departureTime'), isFalse);
    });

    test(
      'transit requests carry departureTime and parse steps + fare',
      () async {
        late http.Request sentRequest;
        final client = _client((request) {
          sentRequest = request;
          return _transitRoute();
        });

        final route = await client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.transit,
          departureTime: DateTime.utc(2026, 6, 27, 16),
        );

        expect(
          sentRequest.headers['X-Goog-FieldMask'],
          GoogleDirectionsClient.transitFieldMask,
        );
        final body = jsonDecode(sentRequest.body) as Map<String, dynamic>;
        expect(body['travelMode'], 'TRANSIT');
        expect(body['departureTime'], '2026-06-27T16:00:00.000Z');
        expect(body.containsKey('routingPreference'), isFalse);

        expect(route.durationMinutes, 26);
        expect(route.fare, r'$4.20');
        expect(route.steps, hasLength(2));

        final walk = route.steps.first;
        expect(walk.isTransit, isFalse);
        expect(walk.travelMode, 'WALK');
        expect(walk.durationMinutes, 5);
        expect(walk.points, hasLength(3));

        final ride = route.steps.last;
        expect(ride.isTransit, isTrue);
        expect(ride.transitLineId, 'bart-red');
        expect(ride.transitLineColorHex, '');
        expect(ride.transitLineLabel, '');
        expect(ride.transitOperatorName, '');
        expect(ride.transitHeadsign, 'Millbrae');
        expect(ride.departureStopName, 'Downtown Berkeley');
        expect(ride.arrivalStopName, 'Embarcadero');
        expect(ride.departureStopLocation?.latitude, closeTo(37.87, 1e-9));
        expect(ride.arrivalStopLocation?.longitude, closeTo(-122.397, 1e-9));
        expect(ride.durationMinutes, 20);
      },
    );

    test(
      'collapses per-turn walk steps into one stretch with the total time',
      () async {
        final client = _client((_) => _turnByTurnTransitRoute());

        final route = await client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.transit,
          departureTime: DateTime.utc(2026, 6, 27, 16),
        );

        expect(route.steps, hasLength(3));

        // 130s + 95s + 75s = 300s rounds once to 5 min (not 3 + 2 + 2).
        final walkToStation = route.steps.first;
        expect(walkToStation.isTransit, isFalse);
        expect(walkToStation.durationMinutes, 5);
        expect(walkToStation.points, hasLength(9));

        expect(route.steps[1].isTransit, isTrue);

        // 70s + 40s = 110s rounds once to 2 min.
        final walkToDestination = route.steps.last;
        expect(walkToDestination.isTransit, isFalse);
        expect(walkToDestination.durationMinutes, 2);
        expect(walkToDestination.points, hasLength(6));
      },
    );

    test(
      'populates line styling for an unknown foreign transit step',
      () async {
        final client = _client((_) => _foreignTransitRoute());

        final route = await client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.transit,
          departureTime: DateTime.utc(2026, 6, 27, 16),
        );

        final ride = route.steps.last;
        expect(ride.isTransit, isTrue);
        expect(ride.transitLineId, 'regional-rail');
        expect(ride.transitLineColorHex, '0019A8');
        expect(ride.transitLineLabel, 'Victoria');
        expect(ride.transitOperatorName, 'Transport for London');
      },
    );

    test('throws with the API error message on HTTP failures', () {
      final client = GoogleDirectionsClient(
        apiKey: 'directions-key',
        baseUrl: 'https://routes.test',
        httpClient: MockClient((request) async {
          return http.Response(
            jsonEncode({
              'error': {'message': 'API key not valid.'},
            }),
            400,
          );
        }),
      );

      expect(
        () => client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.drive,
        ),
        throwsA(
          isA<GoogleDirectionsException>().having(
            (error) => error.message,
            'message',
            'API key not valid.',
          ),
        ),
      );
    });

    test('throws a no-route error when routes are empty', () {
      final client = _client((_) => {'routes': <Object?>[]});

      expect(
        () => client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.transit,
        ),
        throwsA(
          isA<GoogleDirectionsException>().having(
            (error) => error.message,
            'message',
            contains('No transit route'),
          ),
        ),
      );
    });

    test('does not call the network when the API key is missing', () {
      final client = GoogleDirectionsClient(
        apiKey: '',
        baseUrl: 'https://routes.test',
        httpClient: MockClient((request) async {
          fail('The network must not be called without an API key.');
        }),
      );

      expect(
        () => client.fetchRoute(
          origin: _origin,
          destination: _destination,
          mode: DirectionsTravelMode.walk,
        ),
        throwsA(isA<GoogleDirectionsException>()),
      );
    });
  });
}

GoogleDirectionsClient _client(
  Map<String, Object?> Function(http.Request request) responder,
) {
  return GoogleDirectionsClient(
    apiKey: 'directions-key',
    baseUrl: 'https://routes.test',
    httpClient: MockClient((request) async {
      return http.Response(
        jsonEncode(responder(request)),
        200,
        headers: {'content-type': 'application/json'},
      );
    }),
  );
}

Map<String, Object?> _basicRoute() {
  return {
    'routes': [
      {
        'duration': '540s',
        'distanceMeters': 4200,
        'polyline': {'encodedPolyline': _encodedLine},
      },
    ],
  };
}

Map<String, Object?> _transitRoute() {
  return {
    'routes': [
      {
        'duration': '1560s',
        'distanceMeters': 18500,
        'polyline': {'encodedPolyline': _encodedLine},
        'travelAdvisory': {
          'transitFare': {
            'localizedText': {'text': r'$4.20'},
          },
        },
        'legs': [
          {
            'steps': [
              {
                'travelMode': 'WALK',
                'staticDuration': '300s',
                'polyline': {'encodedPolyline': _encodedLine},
              },
              {
                'travelMode': 'TRANSIT',
                'staticDuration': '1200s',
                'polyline': {'encodedPolyline': _encodedLine},
                'transitDetails': {
                  'headsign': 'Millbrae',
                  'stopDetails': {
                    'departureStop': {
                      'name': 'Downtown Berkeley',
                      'location': {
                        'latLng': {
                          'latitude': 37.87,
                          'longitude': -122.268,
                        },
                      },
                    },
                    'arrivalStop': {
                      'name': 'Embarcadero',
                      'location': {
                        'latLng': {
                          'latitude': 37.793,
                          'longitude': -122.397,
                        },
                      },
                    },
                  },
                  'transitLine': {
                    'name': 'BART Red Line',
                    'nameShort': 'Red',
                    'agencies': [
                      {'name': 'BART'},
                    ],
                    'vehicle': {'type': 'HEAVY_RAIL'},
                  },
                },
              },
            ],
          },
        ],
      },
    ],
  };
}

Map<String, Object?> _turnByTurnTransitRoute() {
  Map<String, Object?> walkTurn(String staticDuration) => {
    'travelMode': 'WALK',
    'staticDuration': staticDuration,
    'polyline': {'encodedPolyline': _encodedLine},
  };

  return {
    'routes': [
      {
        'duration': '1560s',
        'distanceMeters': 18500,
        'polyline': {'encodedPolyline': _encodedLine},
        'legs': [
          {
            'steps': [
              walkTurn('130s'),
              walkTurn('95s'),
              walkTurn('75s'),
              {
                'travelMode': 'TRANSIT',
                'staticDuration': '1200s',
                'polyline': {'encodedPolyline': _encodedLine},
                'transitDetails': {
                  'stopDetails': {
                    'departureStop': {'name': 'Downtown Berkeley'},
                    'arrivalStop': {'name': 'Embarcadero'},
                  },
                  'transitLine': {
                    'name': 'BART Red Line',
                    'nameShort': 'Red',
                    'agencies': [
                      {'name': 'BART'},
                    ],
                    'vehicle': {'type': 'HEAVY_RAIL'},
                  },
                },
              },
              walkTurn('70s'),
              walkTurn('40s'),
            ],
          },
        ],
      },
    ],
  };
}

Map<String, Object?> _foreignTransitRoute() {
  return {
    'routes': [
      {
        'duration': '1560s',
        'distanceMeters': 18500,
        'polyline': {'encodedPolyline': _encodedLine},
        'travelAdvisory': {
          'transitFare': {
            'localizedText': {'text': r'$4.20'},
          },
        },
        'legs': [
          {
            'steps': [
              {
                'travelMode': 'WALK',
                'staticDuration': '300s',
                'polyline': {'encodedPolyline': _encodedLine},
              },
              {
                'travelMode': 'TRANSIT',
                'staticDuration': '1200s',
                'polyline': {'encodedPolyline': _encodedLine},
                'transitDetails': {
                  'headsign': 'Brixton',
                  'stopDetails': {
                    'departureStop': {
                      'name': 'Oxford Circus',
                      'location': {
                        'latLng': {
                          'latitude': 51.515,
                          'longitude': -0.1415,
                        },
                      },
                    },
                    'arrivalStop': {
                      'name': 'Victoria',
                      'location': {
                        'latLng': {
                          'latitude': 51.4965,
                          'longitude': -0.1447,
                        },
                      },
                    },
                  },
                  'transitLine': {
                    'name': 'Victoria line',
                    'nameShort': 'Victoria',
                    'color': '#0019A8',
                    'agencies': [
                      {'name': 'Transport for London'},
                    ],
                    'vehicle': {'type': 'HEAVY_RAIL'},
                  },
                },
              },
            ],
          },
        ],
      },
    ],
  };
}
