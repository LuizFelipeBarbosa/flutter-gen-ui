import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transitland_departures.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseTransitlandStops', () {
    test('keys stops by onestop_id when present', () {
      final stops = parseTransitlandStops({
        'stops': [
          {
            'id': 1,
            'onestop_id': 's-9q8y-embarcadero',
            'stop_name': 'Embarcadero',
          },
        ],
      });

      expect(stops, hasLength(1));
      expect(stops.single.key, 's-9q8y-embarcadero');
      expect(stops.single.name, 'Embarcadero');
    });

    test('falls back to numeric id as string when onestop_id missing', () {
      final stops = parseTransitlandStops({
        'stops': [
          {'id': 42, 'stop_name': 'Main St'},
        ],
      });

      expect(stops.single.key, '42');
      expect(stops.single.name, 'Main St');
    });

    test('drops entries with neither onestop_id nor id', () {
      final stops = parseTransitlandStops({
        'stops': [
          {'stop_name': 'No key'},
          {'id': 7, 'stop_name': 'Has key'},
        ],
      });

      expect(stops, hasLength(1));
      expect(stops.single.key, '7');
    });

    test('returns empty list for null/invalid data', () {
      expect(parseTransitlandStops(null), isEmpty);
      expect(parseTransitlandStops('not a map'), isEmpty);
      expect(parseTransitlandStops({'stops': 'nope'}), isEmpty);
    });
  });

  group('selectTransitlandStops', () {
    final stops = [
      const TransitlandStop(key: '1', name: 'Embarcadero'),
      const TransitlandStop(key: '2', name: 'Embarcadero'),
      const TransitlandStop(key: '3', name: 'Powell St'),
      const TransitlandStop(key: '4', name: 'Civic Center'),
    ];

    test('returns empty for empty input', () {
      expect(selectTransitlandStops(const []), isEmpty);
    });

    test('with no stopName, groups by the first stop name', () {
      final selected = selectTransitlandStops(stops);
      expect(selected.map((stop) => stop.key), ['1', '2']);
    });

    test('prefers normalized exact match over substring match', () {
      final withDecoy = [
        const TransitlandStop(key: '5', name: 'Powell St Station'),
        ...stops,
      ];
      final selected = selectTransitlandStops(withDecoy, stopName: 'Powell St');
      expect(selected.map((stop) => stop.key), ['3']);
    });

    test('falls back to substring match either direction', () {
      final selected = selectTransitlandStops(
        stops,
        stopName: 'Powell Street Station',
      );
      expect(selected.map((stop) => stop.key), ['3']);
    });

    test('substring match ignores case and punctuation via normalization', () {
      final selected = selectTransitlandStops(stops, stopName: 'powell-st!!');
      expect(selected.map((stop) => stop.key), ['3']);
    });

    test(
      'requireNameMatch true with no match returns empty list',
      () {
        final selected = selectTransitlandStops(
          stops,
          stopName: 'Nonexistent Stop',
          requireNameMatch: true,
        );
        expect(selected, isEmpty);
      },
    );

    test(
      'requireNameMatch false with no match falls back to first stop group',
      () {
        final selected = selectTransitlandStops(
          stops,
          stopName: 'Nonexistent Stop',
        );
        expect(selected.map((stop) => stop.key), ['1', '2']);
      },
    );

    test('groups platform children sharing the anchor normalized name', () {
      final selected = selectTransitlandStops(stops, stopName: 'embarcadero');
      expect(selected.map((stop) => stop.key), ['1', '2']);
    });

    test('caps result at maxStops', () {
      final manyPlatforms = [
        const TransitlandStop(key: 'a', name: 'Central'),
        const TransitlandStop(key: 'b', name: 'Central'),
        const TransitlandStop(key: 'c', name: 'Central'),
        const TransitlandStop(key: 'd', name: 'Central'),
      ];
      final selected = selectTransitlandStops(
        manyPlatforms,
        stopName: 'Central',
        maxStops: 2,
      );
      expect(selected.map((stop) => stop.key), ['a', 'b']);
    });
  });

  group('selectTransitlandStopGroups', () {
    test('orders groups nearest-first when coordinates are given', () {
      final stops = [
        const TransitlandStop(
          key: 'far',
          name: 'Far Pier',
          lat: 51.52,
          lng: -0.14,
        ),
        const TransitlandStop(
          key: 'near-a',
          name: 'Close Stop',
          lat: 51.508,
          lng: -0.128,
        ),
        const TransitlandStop(
          key: 'near-b',
          name: 'Close Stop',
          lat: 51.5081,
          lng: -0.1281,
        ),
        const TransitlandStop(
          key: 'mid',
          name: 'Mid Station',
          lat: 51.512,
          lng: -0.13,
        ),
      ];

      final groups = selectTransitlandStopGroups(
        stops,
        nearLat: 51.5074,
        nearLng: -0.1278,
      );

      expect(groups.map((group) => group.first.name), [
        'Close Stop',
        'Mid Station',
        'Far Pier',
      ]);
      expect(groups.first.map((stop) => stop.key), ['near-a', 'near-b']);
    });

    test('sorts stops without coordinates last', () {
      final stops = [
        const TransitlandStop(key: 'no-geo', name: 'Mystery Halt'),
        const TransitlandStop(
          key: 'geo',
          name: 'Known Stop',
          lat: 51.508,
          lng: -0.128,
        ),
      ];

      final groups = selectTransitlandStopGroups(
        stops,
        nearLat: 51.5074,
        nearLng: -0.1278,
      );

      expect(groups.map((group) => group.first.key), ['geo', 'no-geo']);
    });

    test('caps the number of groups', () {
      final stops = [
        for (var index = 0; index < 6; index++)
          TransitlandStop(key: 'stop-$index', name: 'Stop $index'),
      ];

      final groups = selectTransitlandStopGroups(stops, maxGroups: 2);
      expect(groups, hasLength(2));
    });

    test(
      'maxDistanceMeters drops far-away and coordinate-less stops',
      () {
        final stops = [
          const TransitlandStop(
            key: 'sf',
            name: 'Union Square',
            lat: 37.788,
            lng: -122.4075,
          ),
          const TransitlandStop(
            key: 'nyc',
            name: 'Union Square',
            lat: 40.7359,
            lng: -73.9904,
          ),
          const TransitlandStop(key: 'no-geo', name: 'Union Square'),
        ];

        final groups = selectTransitlandStopGroups(
          stops,
          stopName: 'Union Square',
          nearLat: 37.7885,
          nearLng: -122.4,
          maxDistanceMeters: 25000,
        );

        expect(groups.single.single.key, 'sf');
      },
    );

    test(
      'maxDistanceMeters with no survivors returns empty',
      () {
        final stops = [
          const TransitlandStop(
            key: 'nyc',
            name: 'Union Square',
            lat: 40.7359,
            lng: -73.9904,
          ),
        ];

        final groups = selectTransitlandStopGroups(
          stops,
          stopName: 'Union Square',
          nearLat: 37.7885,
          nearLng: -122.4,
          maxDistanceMeters: 25000,
        );

        expect(groups, isEmpty);
      },
    );
  });

  group('parseTransitlandStops location types', () {
    test('drops entrances and nodes, keeps stops and stations', () {
      final stops = parseTransitlandStops({
        'stops': [
          {'onestop_id': 's-platform', 'stop_name': 'A', 'location_type': 0},
          {'onestop_id': 's-station', 'stop_name': 'B', 'location_type': 1},
          {'onestop_id': 's-entrance', 'stop_name': 'C', 'location_type': 2},
          {'onestop_id': 's-node', 'stop_name': 'D', 'location_type': 3},
          {'onestop_id': 's-untyped', 'stop_name': 'E'},
        ],
      });

      expect(stops.map((stop) => stop.key), [
        's-platform',
        's-station',
        's-untyped',
      ]);
    });

    test('parses GeoJSON coordinates as lng/lat', () {
      final stops = parseTransitlandStops({
        'stops': [
          {
            'onestop_id': 's-geo',
            'stop_name': 'Geo Stop',
            'geometry': {
              'type': 'Point',
              'coordinates': [-0.1278, 51.5074],
            },
          },
        ],
      });

      expect(stops.single.lat, 51.5074);
      expect(stops.single.lng, -0.1278);
    });
  });

  group('transitlandLineIdFor', () {
    test('null maps to regional-transit', () {
      expect(transitlandLineIdFor(null), regionalTransitLineId);
    });

    test('bus route types', () {
      for (final type in [3, 11, 200, 250, 299, 700, 800, 899]) {
        expect(transitlandLineIdFor(type), regionalBusLineId, reason: '$type');
      }
    });

    test('ferry route types', () {
      for (final type in [4, 1000, 1050, 1099, 1200, 1250, 1299]) {
        expect(
          transitlandLineIdFor(type),
          regionalFerryLineId,
          reason: '$type',
        );
      }
    });

    test('rail route types', () {
      for (final type in [
        0,
        1,
        2,
        5,
        6,
        7,
        12,
        100,
        150,
        199,
        300,
        400,
        499,
        900,
        950,
        999,
        1300,
        1400,
        1499,
      ]) {
        expect(transitlandLineIdFor(type), regionalRailLineId, reason: '$type');
      }
    });

    test('unmapped route types fall back to regional-transit', () {
      for (final type in [8, 9, 10, 13, 500, 600, 1500]) {
        expect(
          transitlandLineIdFor(type),
          regionalTransitLineId,
          reason: '$type',
        );
      }
    });
  });

  group('parseTransitlandDepartureBoard', () {
    test('estimated_utc marks a row live with EstimatedUtc/Expected', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'stop_name': 'Embarcadero',
            'departures': [
              {
                'trip': {
                  'trip_headsign': 'Downtown',
                  'route': {
                    'route_short_name': 'N',
                    'route_long_name': 'N Judah',
                    'route_type': 0,
                    'agency': {'agency_name': 'Muni'},
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:30:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      final departure = board.departures.single;
      expect(departure.live, isTrue);
      expect(departure.serviceTimeKind, 'EstimatedUtc');
      expect(departure.timeStatusLabel, 'Expected');
      expect(departure.minutes, 10);
      expect(
        departure.serviceTime,
        DateTime.utc(2026, 7, 5, 18, 30).toLocal(),
      );
      expect(board.stationName, 'Embarcadero');
      expect(board.agencyName, 'Muni');
    });

    test('scheduled_utc marks a row not live with ScheduledUtc/Scheduled', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'stop_name': 'Embarcadero',
            'departures': [
              {
                'trip': {
                  'trip_headsign': 'Downtown',
                  'route': {
                    'route_short_name': 'N',
                    'route_type': 0,
                    'agency': {'agency_name': 'Muni'},
                  },
                },
                'departure': {'scheduled_utc': '2026-07-05T18:30:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      final departure = board.departures.single;
      expect(departure.live, isFalse);
      expect(departure.serviceTimeKind, 'ScheduledUtc');
      expect(departure.timeStatusLabel, 'Scheduled');
      expect(departure.minutes, 10);
    });

    test(
      'uses offset-carrying scheduled_local when scheduled_utc is missing',
      () {
        final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
        final board = parseTransitlandDepartureBoard({
          'stops': [
            {
              'stop_name': 'Main St',
              'departures': [
                {
                  'departure': {
                    'scheduled_local': '2026-07-05T19:30:00+01:00',
                  },
                  'trip': {
                    'route': {'route_long_name': 'Blue Line'},
                  },
                },
              ],
            },
          ],
        }, fetchedAt: fetchedAt);

        final departure = board.departures.single;
        expect(departure.live, isFalse);
        expect(departure.serviceTimeKind, 'ScheduledUtc');
        expect(departure.minutes, 10);
      },
    );

    test(
      'drops rows whose only timestamps are zoneless — a remote feed clock '
      'must never be read in the device timezone',
      () {
        final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
        final board = parseTransitlandDepartureBoard({
          'stops': [
            {
              'departures': [
                {
                  'service_date': '2026-07-05',
                  'departure_time': '18:30:00',
                  'departure': {'scheduled': '18:30:00'},
                  'trip': {
                    'route': {'route_long_name': 'Zoneless Line'},
                  },
                },
                {
                  'departure': {'scheduled_local': '2026-07-05T18:30:00'},
                  'trip': {
                    'route': {'route_long_name': 'Offsetless Local'},
                  },
                },
              ],
            },
          ],
        }, fetchedAt: fetchedAt);

        expect(board.departures, isEmpty);
      },
    );

    test('rows more than 60s in the past are dropped', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'route': {'route_long_name': 'Too Late'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:18:59Z'},
              },
              {
                'trip': {
                  'route': {'route_long_name': 'Just In Time'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:19:05Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      expect(board.departures, hasLength(1));
      expect(board.departures.single.destination, 'Just In Time');
      expect(board.departures.single.minutes, 0);
    });

    test('minutes are rounded from now and clamped to >= 0', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'route': {'route_long_name': 'Rounds Down'},
                },
                // 44 seconds -> rounds to 1 minute (0.73 rounds to 1).
                'departure': {'estimated_utc': '2026-07-05T18:20:44Z'},
              },
              {
                'trip': {
                  'route': {'route_long_name': 'Already Due'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:20:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      final byDestination = {
        for (final departure in board.departures)
          departure.destination: departure,
      };
      expect(byDestination['Rounds Down']!.minutes, 1);
      expect(byDestination['Already Due']!.minutes, 0);
    });

    test('lineFilter matches route_short_name/route_long_name/route_id', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      Object data() => {
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'route': {
                    'route_short_name': 'N',
                    'route_long_name': 'N Judah',
                    'route_id': 'r-n-judah',
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
              {
                'trip': {
                  'route': {
                    'route_short_name': 'K',
                    'route_long_name': 'K Ingleside',
                    'route_id': 'r-k-ingleside',
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:26:00Z'},
              },
            ],
          },
        ],
      };

      final byShortName = parseTransitlandDepartureBoard(
        data(),
        fetchedAt: fetchedAt,
        lineFilter: 'n',
      );
      expect(byShortName.departures.single.lineLabel, 'N');

      final byLongName = parseTransitlandDepartureBoard(
        data(),
        fetchedAt: fetchedAt,
        lineFilter: 'K Ingleside',
      );
      expect(byLongName.departures.single.lineLabel, 'K');

      final byRouteId = parseTransitlandDepartureBoard(
        data(),
        fetchedAt: fetchedAt,
        lineFilter: 'r-n-judah',
      );
      expect(byRouteId.departures.single.lineLabel, 'N');

      final byNoMatch = parseTransitlandDepartureBoard(
        data(),
        fetchedAt: fetchedAt,
        lineFilter: 'nonexistent',
      );
      expect(byNoMatch.departures, isEmpty);
    });

    group('lineColorHex validation', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);

      TransitlandBoard boardWithColor(String? color) {
        return parseTransitlandDepartureBoard({
          'stops': [
            {
              'departures': [
                {
                  'trip': {
                    'route': {
                      'route_long_name': 'Colored Line',
                      'route_color': ?color,
                    },
                  },
                  'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
                },
              ],
            },
          ],
        }, fetchedAt: fetchedAt);
      }

      test('valid 6-digit hex is uppercased', () {
        expect(
          boardWithColor('1a2b3c').departures.single.lineColorHex,
          '1A2B3C',
        );
      });

      test('accepts # prefix and strips it', () {
        expect(
          boardWithColor('#1a2b3c').departures.single.lineColorHex,
          '1A2B3C',
        );
      });

      test('invalid hex (wrong length) returns null', () {
        expect(boardWithColor('1a2b3').departures.single.lineColorHex, isNull);
      });

      test('invalid hex (non-hex chars) returns null', () {
        expect(boardWithColor('zzzzzz').departures.single.lineColorHex, isNull);
      });

      test('missing color returns null', () {
        expect(boardWithColor(null).departures.single.lineColorHex, isNull);
      });
    });

    test('destination falls back to route_long_name then Transit', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'trip_headsign': 'Headsign Wins',
                  'route': {'route_long_name': 'Long Name'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
              {
                'trip': {
                  'route': {'route_long_name': 'Long Name Only'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:26:00Z'},
              },
              {
                'trip': {'route': <String, Object?>{}},
                'departure': {'estimated_utc': '2026-07-05T18:27:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      final byDestination = {
        for (final departure in board.departures)
          departure.destination: departure,
      };
      expect(byDestination.containsKey('Headsign Wins'), isTrue);
      expect(byDestination.containsKey('Long Name Only'), isTrue);
      expect(byDestination.containsKey('Transit'), isTrue);
    });

    test('lineLabel falls back from route_short_name to route_long_name', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'route': {
                    'route_short_name': 'N',
                    'route_long_name': 'N Judah',
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
              {
                'trip': {
                  'route': {'route_long_name': 'Only Long Name'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:26:00Z'},
              },
              {
                'trip': {'route': <String, Object?>{}},
                'departure': {'estimated_utc': '2026-07-05T18:27:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      final byDestination = {
        for (final departure in board.departures)
          departure.destination: departure,
      };
      expect(byDestination['Transit']!.lineLabel, isNull);
      expect(byDestination['Only Long Name']!.lineLabel, 'Only Long Name');
      final withShortName = board.departures.firstWhere(
        (departure) => departure.lineLabel == 'N',
      );
      expect(withShortName.lineLabel, 'N');
    });

    test('operatorName falls back to null when agency_name is missing', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'departures': [
              {
                'trip': {
                  'route': {'route_long_name': 'No Agency'},
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      expect(board.departures.single.operatorName, isNull);
      expect(board.agencyName, isNull);
    });

    test('stationName and agencyName come from the first non-empty values', () {
      final fetchedAt = DateTime.utc(2026, 7, 5, 18, 20);
      final board = parseTransitlandDepartureBoard({
        'stops': [
          {
            'stop_name': '',
            'departures': [
              {
                'trip': {
                  'route': {
                    'route_long_name': 'Line A',
                    'agency': {'agency_name': ''},
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
            ],
          },
          {
            'stop_name': 'Second Stop',
            'departures': [
              {
                'trip': {
                  'route': {
                    'route_long_name': 'Line B',
                    'agency': {'agency_name': 'Agency B'},
                  },
                },
                'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
              },
            ],
          },
        ],
      }, fetchedAt: fetchedAt);

      expect(board.stationName, 'Second Stop');
      expect(board.agencyName, 'Agency B');
    });

    test('handles empty/null input gracefully', () {
      final board = parseTransitlandDepartureBoard(
        null,
        fetchedAt: DateTime.utc(2026, 7, 5),
      );
      expect(board.departures, isEmpty);
      expect(board.stationName, isNull);
      expect(board.agencyName, isNull);
    });
  });
}
