import 'dart:async';
import 'dart:convert';

import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('LiveDeparturesClient 511 support', () {
    test('requires KEY_511 for 511 calls', () {
      final emptyKey = ''.trim();
      final client = LiveDeparturesClient(
        key511: emptyKey,
        httpClient: MockClient((_) async {
          fail('511 requests should not run without a token');
        }),
      );

      expect(
        client.fetch511Departures(agency: 'SF', stopCode: '15184'),
        throwsA(
          isA<LiveDeparturesException>().having(
            (error) => error.message,
            'message',
            contains('KEY_511'),
          ),
        ),
      );
    });

    test('filters and caches monitored agencies', () async {
      var operatorRequests = 0;
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/operators') {
            operatorRequests += 1;
            return _jsonResponse({
              'operators': [
                {'Id': 'SF', 'Name': 'Muni', 'Monitored': true},
                {'Id': '5E', 'Name': 'Internal 511', 'Monitored': true},
                {'Id': 'ZZ', 'Name': 'Static Only', 'Monitored': false},
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      final first = await client.monitoredAgencies();
      final second = await client.monitoredAgencies();

      expect(first.map((agency) => agency.id), ['SF']);
      expect(second, same(first));
      expect(operatorRequests, 1);
    });

    test(
      'resolves agency and stop names, strips BOM, and parses SIRI times',
      () async {
        final requests = <Uri>[];
        final client = LiveDeparturesClient(
          key511: 'test-511-key',
          now: () => DateTime.parse('2026-06-26T12:00:00Z'),
          httpClient: MockClient((request) async {
            requests.add(request.url);
            return switch (request.url.path) {
              '/transit/operators' => _jsonResponse({
                'operators': [
                  {'Id': 'SF', 'Name': 'Muni', 'Monitored': true},
                ],
              }),
              '/transit/stops' => _jsonResponse({
                'stops': [
                  {'StopCode': '15184', 'Name': 'Metro Embarcadero'},
                ],
              }),
              '/transit/lines' => _jsonResponse({
                'lines': [
                  {'Id': 'N', 'Name': 'N Judah', 'TransportMode': 'tram'},
                  {'Id': 'K', 'Name': 'K Ingleside', 'TransportMode': 'tram'},
                ],
              }),
              '/transit/StopMonitoring' => _jsonResponse(
                _siri([
                  _visit(
                    line: 'N',
                    publishedLine: 'N',
                    destination: 'Ocean Beach',
                    stopName: 'Embarcadero Station',
                    expectedDeparture: '2026-06-26T12:04:00Z',
                  ),
                  _visit(
                    line: 'K',
                    publishedLine: 'K',
                    destination: 'Balboa Park',
                    stopName: 'Embarcadero Station',
                    expectedArrival: '2026-06-26T12:06:00Z',
                  ),
                  _visit(
                    line: 'N',
                    publishedLine: 'N',
                    destination: 'Caltrain',
                    stopName: 'Embarcadero Station',
                    aimedDeparture: '2026-06-26T12:08:00Z',
                  ),
                ]),
                prefixBom: true,
              ),
              _ => http.Response('not found', 404),
            };
          }),
        );

        final board = await client.fetch511Departures(
          agencyName: 'Muni',
          stopName: 'Metro Embarcadero',
        );

        expect(board.station, 'Embarcadero Station');
        expect(board.sourceLabel, 'Muni');
        expect(board.departures.map((departure) => departure.minutes), [
          4,
          6,
          8,
        ]);
        expect(board.departures.first.line, 'muni-n');
        expect(board.departures.first.lineLabel, 'N Judah');
        expect(board.departures.first.operatorName, 'Muni');
        expect(board.departures.first.mode, 'tram');

        final stopMonitoringUrl = requests.singleWhere(
          (url) => url.path == '/transit/StopMonitoring',
        );
        expect(stopMonitoringUrl.queryParameters['agency'], 'SF');
        expect(stopMonitoringUrl.queryParameters['stopcode'], '15184');
        expect(stopMonitoringUrl.queryParameters['api_key'], 'test-511-key');
      },
    );

    test(
      'preserves 511 time precedence, timezone offsets, and clamped minutes',
      () async {
        final client = LiveDeparturesClient(
          key511: 'test-511-key',
          now: () => DateTime.parse('2026-06-26T12:00:30Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/transit/StopMonitoring') {
              return _jsonResponse(
                _siri([
                  _visit(
                    line: 'N',
                    publishedLine: 'N',
                    destination: 'Expected departure wins',
                    stopName: 'Embarcadero Station',
                    expectedDeparture: '2026-06-26T12:06:00Z',
                    expectedArrival: '2026-06-26T12:01:00Z',
                    aimedDeparture: '2026-06-26T12:02:00Z',
                    aimedArrival: '2026-06-26T12:03:00Z',
                  ),
                  _visit(
                    line: 'K',
                    publishedLine: 'K',
                    destination: 'Expected arrival wins',
                    stopName: 'Embarcadero Station',
                    expectedArrival: '2026-06-26T05:02:00-07:00',
                    aimedDeparture: '2026-06-26T12:04:00Z',
                  ),
                  _visit(
                    line: 'M',
                    publishedLine: 'M',
                    destination: 'Aimed departure wins',
                    stopName: 'Embarcadero Station',
                    aimedDeparture: '2026-06-26T12:08:00Z',
                    aimedArrival: '2026-06-26T12:05:00Z',
                  ),
                  _visit(
                    line: 'T',
                    publishedLine: 'T',
                    destination: 'Past aimed arrival clamps',
                    stopName: 'Embarcadero Station',
                    aimedArrival: '2026-06-26T04:59:00-07:00',
                  ),
                ]),
              );
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch511Departures(
          agency: 'SF',
          stopCode: '15184',
        );

        expect(board.fetchedAt, DateTime.parse('2026-06-26T12:00:30Z'));

        final departuresByDestination = {
          for (final departure in board.departures)
            departure.destination: departure,
        };
        final expectedDeparture =
            departuresByDestination['Expected departure wins']!;
        expect(expectedDeparture.minutes, 6);
        expect(expectedDeparture.serviceTimeKind, 'ExpectedDepartureTime');
        expect(expectedDeparture.timeStatusLabel, 'Expected');
        expect(
          expectedDeparture.serviceTime,
          DateTime.parse('2026-06-26T12:06:00Z'),
        );

        final expectedArrival =
            departuresByDestination['Expected arrival wins']!;
        expect(expectedArrival.minutes, 2);
        expect(expectedArrival.serviceTimeKind, 'ExpectedArrivalTime');
        expect(expectedArrival.timeStatusLabel, 'Expected');
        expect(
          expectedArrival.serviceTime!.isAtSameMomentAs(
            DateTime.parse('2026-06-26T12:02:00Z'),
          ),
          isTrue,
        );

        final aimedDeparture = departuresByDestination['Aimed departure wins']!;
        expect(aimedDeparture.minutes, 8);
        expect(aimedDeparture.serviceTimeKind, 'AimedDepartureTime');
        expect(aimedDeparture.timeStatusLabel, 'Scheduled');
        expect(
          aimedDeparture.serviceTime,
          DateTime.parse('2026-06-26T12:08:00Z'),
        );

        final pastAimedArrival =
            departuresByDestination['Past aimed arrival clamps']!;
        expect(pastAimedArrival.minutes, 0);
        expect(pastAimedArrival.serviceTimeKind, 'AimedArrivalTime');
        expect(pastAimedArrival.timeStatusLabel, 'Scheduled');
      },
    );

    test(
      'ignores stale 511 times before applying field precedence',
      () async {
        final client = LiveDeparturesClient(
          key511: 'test-511-key',
          now: () => DateTime.parse('2026-06-26T12:00:30Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/transit/StopMonitoring') {
              return _jsonResponse(
                _siri([
                  _visit(
                    line: 'N',
                    publishedLine: 'N',
                    destination: 'Stale expected falls back',
                    stopName: 'Embarcadero Station',
                    expectedDeparture: '2026-06-26T11:57:00Z',
                    aimedDeparture: '2026-06-26T12:07:00Z',
                  ),
                  _visit(
                    line: 'K',
                    publishedLine: 'K',
                    destination: 'Near-past expected clamps',
                    stopName: 'Embarcadero Station',
                    expectedDeparture: '2026-06-26T11:59:00Z',
                    aimedDeparture: '2026-06-26T12:04:00Z',
                  ),
                  _visit(
                    line: 'M',
                    publishedLine: 'M',
                    destination: 'Stale only skipped',
                    stopName: 'Embarcadero Station',
                    expectedDeparture: '2026-06-26T11:55:00Z',
                  ),
                ]),
              );
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch511Departures(
          agency: 'SF',
          stopCode: '15184',
        );

        final departuresByDestination = {
          for (final departure in board.departures)
            departure.destination: departure,
        };
        expect(departuresByDestination, isNot(contains('Stale only skipped')));

        final fallback = departuresByDestination['Stale expected falls back']!;
        expect(fallback.minutes, 7);
        expect(fallback.serviceTimeKind, 'AimedDepartureTime');
        expect(fallback.timeStatusLabel, 'Scheduled');
        expect(
          fallback.serviceTime,
          DateTime.parse('2026-06-26T12:07:00Z'),
        );

        final nearPast = departuresByDestination['Near-past expected clamps']!;
        expect(nearPast.minutes, 0);
        expect(nearPast.serviceTimeKind, 'ExpectedDepartureTime');
        expect(nearPast.timeStatusLabel, 'Expected');
      },
    );

    test('uses local Muni stop codes for 4th and King', () async {
      final requests = <Uri>[];
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        now: () => DateTime.parse('2026-06-26T12:00:00Z'),
        httpClient: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/transit/stops') {
            fail('4th & King should use local stop-code aliases');
          }
          return switch (request.url.path) {
            '/transit/operators' => _jsonResponse({
              'operators': [
                {'Id': 'SF', 'Name': 'Muni', 'Monitored': true},
              ],
            }),
            '/transit/lines' => _jsonResponse({
              'lines': [
                {'Id': 'N', 'Name': 'N Judah', 'TransportMode': 'tram'},
                {'Id': 'T', 'Name': 'T Third', 'TransportMode': 'tram'},
                {'Id': '91', 'Name': '91 Owl', 'TransportMode': 'bus'},
              ],
            }),
            '/transit/StopMonitoring' => _jsonResponse(
              _siri([
                _visit(
                  line: _lineForStopCode(
                    request.url.queryParameters['stopcode'],
                  ),
                  publishedLine: _lineForStopCode(
                    request.url.queryParameters['stopcode'],
                  ),
                  destination: 'Inbound',
                  stopName: '4th & King',
                  expectedDeparture: '2026-06-26T12:05:00Z',
                ),
              ]),
            ),
            _ => http.Response('not found', 404),
          };
        }),
      );

      final board = await client.fetch511Departures(
        agency: 'SF',
        stopName: '4th & King',
      );

      final stopCodes = requests
          .where((url) => url.path == '/transit/StopMonitoring')
          .map((url) => url.queryParameters['stopcode'])
          .toSet();
      expect(stopCodes, {'15239', '15240', '17166', '17397', '17405'});
      expect(board.station, '4th & King');
      expect(board.departures, hasLength(5));
      expect(
        board.departures.map((departure) => departure.line).toSet(),
        containsAll({'muni-n', 'muni-t', regionalBusLineId}),
      );
    });

    test('filters local Muni stop-code aliases by line', () async {
      final requests = <Uri>[];
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        now: () => DateTime.parse('2026-06-26T12:00:00Z'),
        httpClient: MockClient((request) async {
          requests.add(request.url);
          return switch (request.url.path) {
            '/transit/operators' => _jsonResponse({
              'operators': [
                {'Id': 'SF', 'Name': 'Muni', 'Monitored': true},
              ],
            }),
            '/transit/lines' => _jsonResponse({
              'lines': [
                {'Id': 'T', 'Name': 'T Third', 'TransportMode': 'tram'},
              ],
            }),
            '/transit/StopMonitoring' => _jsonResponse(
              _siri([
                _visit(
                  line: 'T',
                  publishedLine: 'T',
                  destination: 'Chinatown',
                  stopName: '4th & King',
                  expectedDeparture: '2026-06-26T12:05:00Z',
                ),
              ]),
            ),
            _ => http.Response('not found', 404),
          };
        }),
      );

      await client.fetch511Departures(
        agency: 'SF',
        stopName: '4th & King',
        lineFilter: 'T Third',
      );

      final stopCodes = requests
          .where((url) => url.path == '/transit/StopMonitoring')
          .map((url) => url.queryParameters['stopcode'])
          .toList();
      expect(stopCodes, ['17166', '17397']);
    });

    test('maps non-core monitored operators to generic line styles', () async {
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        now: () => DateTime.parse('2026-06-26T12:00:00Z'),
        httpClient: MockClient((request) async {
          return switch (request.url.path) {
            '/transit/operators' => _jsonResponse({
              'operators': [
                {'Id': 'VT', 'Name': 'VTA', 'Monitored': true},
              ],
            }),
            '/transit/lines' => _jsonResponse({
              'lines': [
                {'Id': '22', 'Name': '22 Local', 'TransportMode': 'bus'},
              ],
            }),
            '/transit/StopMonitoring' => _jsonResponse(
              _siri([
                _visit(
                  line: '22',
                  publishedLine: '22',
                  destination: 'Palo Alto',
                  stopName: 'Santa Clara Transit Center',
                  expectedDeparture: '2026-06-26T12:05:00Z',
                ),
              ]),
            ),
            _ => http.Response('not found', 404),
          };
        }),
      );

      final board = await client.fetch511Departures(
        agency: 'VT',
        stopCode: '64723',
      );

      expect(board.sourceLabel, 'VTA');
      expect(board.departures.single.line, regionalBusLineId);
      expect(board.departures.single.lineLabel, '22 Local');
      expect(board.departures.single.operatorName, 'VTA');
    });

    test('surfaces SIRI error payloads', () {
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/StopMonitoring') {
            return _jsonResponse({
              'ServiceDelivery': {
                'StopMonitoringDelivery': {
                  'ErrorCondition': {
                    'Description': 'Invalid stop code',
                  },
                },
              },
            });
          }
          return http.Response('not found', 404);
        }),
      );

      expect(
        client.fetch511Departures(agency: 'SF', stopCode: 'bad-stop'),
        throwsA(
          isA<LiveDeparturesException>().having(
            (error) => error.message,
            'message',
            contains('Invalid stop code'),
          ),
        ),
      );
    });

    test('caches live departure boards for the configured TTL', () async {
      var now = DateTime.parse('2026-06-26T12:00:00Z');
      var stopMonitoringRequests = 0;
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        now: () => now,
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/lines') {
            return _jsonResponse({
              'lines': [
                {'Id': 'N', 'Name': 'N Judah', 'TransportMode': 'tram'},
              ],
            });
          }
          if (request.url.path == '/transit/StopMonitoring') {
            stopMonitoringRequests += 1;
            return _jsonResponse(
              _siri([
                _visit(
                  line: 'N',
                  publishedLine: 'N',
                  destination: 'Ocean Beach',
                  stopName: 'Embarcadero Station',
                  expectedDeparture: '2026-06-26T12:04:00Z',
                ),
              ]),
            );
          }
          return http.Response('not found', 404);
        }),
      );

      await client.fetch511Departures(agency: 'SF', stopCode: '15184');
      await client.fetch511Departures(agency: 'SF', stopCode: '15184');
      now = now.add(const Duration(seconds: 61));
      await client.fetch511Departures(agency: 'SF', stopCode: '15184');

      expect(stopMonitoringRequests, 2);
    });

    test('parses stops from the live SIRI dataObjects envelope', () async {
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/stops') {
            // The live endpoint's actual shape (observed 2026-07-06), unlike
            // operators/lines which return bare arrays.
            return _jsonResponse({
              'Contents': {
                'ResponseTimestamp': '2026-07-06T01:01:56-07:00',
                'dataObjects': {
                  'id': 'SF',
                  'ScheduledStopPoint': [
                    {
                      'id': '16186',
                      'Name': '1076 Rhode Island St',
                      'Location': {
                        'Longitude': '-122.401842',
                        'Latitude': '37.75617',
                      },
                      'StopType': 'onstreetBus',
                    },
                    {
                      'id': '15184',
                      'Name': 'Van Ness Station',
                      'StopType': 'metroStation',
                    },
                  ],
                },
              },
            });
          }
          return http.Response('not found', 404);
        }),
      );

      final stops = await client.stopsForAgency('SF');

      expect(stops, hasLength(2));
      expect(stops.first.code, '16186');
      expect(stops.first.name, '1076 Rhode Island St');
      expect(stops.last.code, '15184');
      expect(stops.last.name, 'Van Ness Station');
    });

    test(
      'resolves a station name to its platform stops when no exact match',
      () async {
        final monitoredCodes = <String>[];
        final client = LiveDeparturesClient(
          key511: 'test-511-key',
          now: () => DateTime.parse('2026-06-26T12:00:00Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/transit/operators') {
              return _jsonResponse({
                'operators': [
                  {'Id': 'SF', 'Name': 'San Francisco Muni', 'Monitored': true},
                ],
              });
            }
            if (request.url.path == '/transit/lines') {
              return _jsonResponse({'lines': <Object>[]});
            }
            if (request.url.path == '/transit/stops') {
              return _jsonResponse({
                'Contents': {
                  'dataObjects': {
                    'id': 'SF',
                    'ScheduledStopPoint': [
                      {'id': '15419', 'Name': 'Metro Van Ness Station'},
                      {'id': '16996', 'Name': 'Van Ness Station Outbound'},
                      {'id': '16806', 'Name': 'Van Ness Ave & Bay St'},
                      {'id': '18092', 'Name': 'Van Ness Ave & Bush St'},
                    ],
                  },
                },
              });
            }
            if (request.url.path == '/transit/StopMonitoring') {
              monitoredCodes.add(
                request.url.queryParameters['stopcode'] ?? '',
              );
              return _jsonResponse(
                _siri([
                  _visit(
                    line: 'N',
                    publishedLine: 'N',
                    destination: 'Ocean Beach',
                    stopName: 'Van Ness Station',
                    expectedDeparture: '2026-06-26T12:04:00Z',
                  ),
                ]),
              );
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch511Departures(
          agency: 'SF',
          stopName: 'Van Ness',
        );

        // Both named platforms are queried; the cross-street bus stops
        // ("Van Ness Ave & ...") are not.
        expect(monitoredCodes, unorderedEquals(['15419', '16996']));
        expect(board.departures, isNotEmpty);
      },
    );

    test("monitors a station's platforms in parallel", () async {
      // Each platform's response is held until the other platform's request
      // has arrived — this only completes if the two StopMonitoring calls
      // are in flight concurrently (the serial version would deadlock and
      // time out).
      final bothArrived = Completer<void>();
      var monitoringArrivals = 0;
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        now: () => DateTime.parse('2026-06-26T12:00:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/operators') {
            return _jsonResponse({
              'operators': [
                {'Id': 'SF', 'Name': 'San Francisco Muni', 'Monitored': true},
              ],
            });
          }
          if (request.url.path == '/transit/lines') {
            return _jsonResponse({'lines': <Object>[]});
          }
          if (request.url.path == '/transit/stops') {
            return _jsonResponse({
              'Contents': {
                'dataObjects': {
                  'id': 'SF',
                  'ScheduledStopPoint': [
                    {'id': '15419', 'Name': 'Metro Van Ness Station'},
                    {'id': '16996', 'Name': 'Van Ness Station Outbound'},
                  ],
                },
              },
            });
          }
          if (request.url.path == '/transit/StopMonitoring') {
            monitoringArrivals += 1;
            if (monitoringArrivals == 2) bothArrived.complete();
            await bothArrived.future;
            return _jsonResponse(
              _siri([
                _visit(
                  line: 'N',
                  publishedLine: 'N',
                  destination: 'Ocean Beach',
                  stopName: 'Van Ness Station',
                  expectedDeparture: '2026-06-26T12:04:00Z',
                ),
              ]),
            );
          }
          return http.Response('not found', 404);
        }),
      );

      final board = await client.fetch511Departures(
        agency: 'SF',
        stopName: 'Van Ness',
      );

      expect(board.departures, hasLength(2));
    });

    test('rejects a stop name matching too many station platforms', () {
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/operators') {
            return _jsonResponse({
              'operators': [
                {'Id': 'SF', 'Name': 'San Francisco Muni', 'Monitored': true},
              ],
            });
          }
          if (request.url.path == '/transit/stops') {
            return _jsonResponse({
              'Contents': {
                'dataObjects': {
                  'id': 'SF',
                  'ScheduledStopPoint': [
                    for (var index = 0; index < 5; index++)
                      {'id': '$index', 'Name': 'Metro Station $index'},
                  ],
                },
              },
            });
          }
          return http.Response('not found', 404);
        }),
      );

      expect(
        client.fetch511Departures(agency: 'SF', stopName: 'Metro'),
        throwsA(
          isA<LiveDeparturesException>().having(
            (error) => error.message,
            'message',
            contains('ambiguous'),
          ),
        ),
      );
    });

    test('still parses stops from a bare stops list', () async {
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/stops') {
            return _jsonResponse({
              'stops': [
                {'StopCode': '15184', 'Name': 'Van Ness Station'},
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      final stops = await client.stopsForAgency('SF');

      expect(stops, hasLength(1));
      expect(stops.single.code, '15184');
      expect(stops.single.name, 'Van Ness Station');
    });
  });

  group('Transitland departures', () {
    test('requires TRANSITLAND_API_KEY for global calls', () {
      final emptyKey = ''.trim();
      final client = LiveDeparturesClient(
        transitlandApiKey: emptyKey,
        httpClient: MockClient((_) async {
          fail('Transitland requests should not run without a token');
        }),
      );

      expect(
        client.fetch(const LiveDeparturesRequest.global(stopName: 'Central')),
        throwsA(
          isA<LiveDeparturesException>().having(
            (error) => error.message,
            'message',
            contains('TRANSITLAND_API_KEY'),
          ),
        ),
      );
    });

    test(
      'lat/lng radius search hits /stops then /departures per matched stop',
      () async {
        final requests = <Uri>[];
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => DateTime.parse('2026-07-05T18:20:00Z'),
          httpClient: MockClient((request) async {
            requests.add(request.url);
            if (request.url.path == '/api/v2/rest/stops') {
              return _jsonResponse({
                'stops': [
                  {
                    'onestop_id': 's-central-1',
                    'id': 1,
                    'stop_name': 'Central Station',
                  },
                ],
              });
            }
            if (request.url.path ==
                '/api/v2/rest/stops/s-central-1/departures') {
              return _jsonResponse({
                'stops': [
                  {
                    'stop_name': 'Central Station',
                    'departures': [
                      {
                        'trip': {
                          'trip_headsign': 'Uptown',
                          'route': {
                            'route_short_name': 'A',
                            'route_color': '1a2b3c',
                            'agency': {'agency_name': 'City Transit'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:30:00Z',
                        },
                      },
                      {
                        'trip': {
                          'trip_headsign': 'Downtown',
                          'route': {
                            'route_short_name': 'B',
                            'agency': {'agency_name': 'City Transit'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:25:00Z',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch(
          const LiveDeparturesRequest.global(
            lat: 37.1,
            lng: -122.1,
            radiusMeters: 500,
          ),
        );

        // Near-me searches probe a tight 400 m ring first; the wider
        // requested radius only runs when the tight ring comes up empty.
        final stopsUrl = requests.singleWhere(
          (url) => url.path == '/api/v2/rest/stops',
        );
        expect(stopsUrl.queryParameters['apikey'], 'test-tl-key');
        expect(stopsUrl.queryParameters['lat'], '37.1');
        expect(stopsUrl.queryParameters['lon'], '-122.1');
        expect(stopsUrl.queryParameters['radius'], '400');

        expect(
          requests
              .where(
                (url) =>
                    url.path == '/api/v2/rest/stops/s-central-1/departures',
              )
              .length,
          1,
        );

        expect(board.station, 'Central Station');
        expect(board.sourceLabel, 'City Transit');
        expect(board.departures.map((departure) => departure.minutes), [5, 10]);
        expect(
          board.departures
              .firstWhere(
                (departure) => departure.destination == 'Uptown',
              )
              .lineColorHex,
          '1A2B3C',
        );
      },
    );

    test(
      'a nearest stop group with no departures falls through to the next',
      () async {
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => DateTime.parse('2026-07-05T18:20:00Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v2/rest/stops') {
              return _jsonResponse({
                'stops': [
                  {
                    'onestop_id': 's-pier-1',
                    'id': 1,
                    'stop_name': 'Embankment Pier',
                  },
                  {
                    'onestop_id': 's-charing-1',
                    'id': 2,
                    'stop_name': 'Charing Cross',
                  },
                ],
              });
            }
            if (request.url.path == '/api/v2/rest/stops/s-pier-1/departures') {
              return _jsonResponse({
                'stops': [
                  {'stop_name': 'Embankment Pier', 'departures': <Object?>[]},
                ],
              });
            }
            if (request.url.path ==
                '/api/v2/rest/stops/s-charing-1/departures') {
              return _jsonResponse({
                'stops': [
                  {
                    'stop_name': 'Charing Cross',
                    'departures': [
                      {
                        'trip': {
                          'trip_headsign': 'Dartford',
                          'route': {
                            'route_short_name': 'SE',
                            'agency': {'agency_name': 'National Rail'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:26:00Z',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch(
          const LiveDeparturesRequest.global(lat: 51.507, lng: -0.127),
        );

        expect(board.station, 'Charing Cross');
        expect(board.sourceLabel, 'National Rail');
        expect(board.departures.single.destination, 'Dartford');
      },
    );

    test('radius clamps request radius to at most 10000', () async {
      final requests = <Uri>[];
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({'stops': <Object?>[]});
          }
          return http.Response('not found', 404);
        }),
      );

      await expectLater(
        client.fetch(
          const LiveDeparturesRequest.global(
            lat: 37.1,
            lng: -122.1,
            radiusMeters: 99999,
          ),
        ),
        throwsA(isA<LiveDeparturesException>()),
      );

      final stopsUrls = requests
          .where((url) => url.path == '/api/v2/rest/stops')
          .toList();
      expect(
        stopsUrls.map((url) => url.queryParameters['radius']),
        ['400', '10000'],
      );
    });

    test('stopName-only request uses the search endpoint', () async {
      final requests = <Uri>[];
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          requests.add(request.url);
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {'onestop_id': 's-1', 'stop_name': 'Central Station'},
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
            return _jsonResponse({
              'stops': [
                {
                  'stop_name': 'Central Station',
                  'departures': [
                    {
                      'trip': {
                        'route': {
                          'route_long_name': 'Line 1',
                          'agency': {'agency_name': 'Agency'},
                        },
                      },
                      'departure': {'estimated_utc': '2026-07-05T18:25:00Z'},
                    },
                  ],
                },
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      await client.fetch(
        const LiveDeparturesRequest.global(stopName: 'Central Station'),
      );

      final stopsUrl = requests.singleWhere(
        (url) => url.path == '/api/v2/rest/stops',
      );
      expect(stopsUrl.queryParameters['search'], 'Central Station');
      expect(stopsUrl.queryParameters.containsKey('lat'), isFalse);
    });

    test(
      'name mismatch in radius results falls back to the search endpoint',
      () async {
        final requests = <Uri>[];
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => DateTime.parse('2026-07-05T18:20:00Z'),
          httpClient: MockClient((request) async {
            requests.add(request.url);
            if (request.url.path == '/api/v2/rest/stops') {
              if (request.url.queryParameters.containsKey('lat')) {
                return _jsonResponse({
                  'stops': [
                    {'onestop_id': 's-other', 'stop_name': 'Nowhere Close'},
                  ],
                });
              }
              return _jsonResponse({
                'stops': [
                  {
                    'onestop_id': 's-match',
                    'stop_name': 'Union Square',
                    'geometry': {
                      'type': 'Point',
                      'coordinates': [-122.11, 37.11],
                    },
                  },
                ],
              });
            }
            if (request.url.path == '/api/v2/rest/stops/s-match/departures') {
              return _jsonResponse({
                'stops': [
                  {
                    'stop_name': 'Union Square',
                    'departures': [
                      {
                        'trip': {
                          'route': {
                            'route_long_name': 'Line 1',
                            'agency': {'agency_name': 'Agency'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:25:00Z',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch(
          const LiveDeparturesRequest.global(
            stopName: 'Union Square',
            lat: 37.1,
            lng: -122.1,
          ),
        );

        final radiusUrl = requests.firstWhere(
          (url) =>
              url.path == '/api/v2/rest/stops' &&
              url.queryParameters.containsKey('lat'),
        );
        final searchUrl = requests.firstWhere(
          (url) =>
              url.path == '/api/v2/rest/stops' &&
              url.queryParameters.containsKey('search'),
        );
        expect(radiusUrl, isNotNull);
        expect(searchUrl.queryParameters['search'], 'Union Square');
        expect(board.station, 'Union Square');
      },
    );

    test(
      'search fallback rejects a same-named stop in another city',
      () async {
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => DateTime.parse('2026-07-05T18:20:00Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v2/rest/stops') {
              if (request.url.queryParameters.containsKey('lat')) {
                return _jsonResponse({'stops': <Object?>[]});
              }
              // The text search matches by name only — this Union Square is
              // in New York, ~4,000 km from the requested SF coordinates.
              return _jsonResponse({
                'stops': [
                  {
                    'onestop_id': 's-nyc',
                    'stop_name': 'Union Square',
                    'geometry': {
                      'type': 'Point',
                      'coordinates': [-73.9904, 40.7359],
                    },
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        await expectLater(
          client.fetch(
            const LiveDeparturesRequest.global(
              stopName: 'Union Square',
              lat: 37.788,
              lng: -122.4075,
            ),
          ),
          throwsA(
            isA<LiveDeparturesException>().having(
              (error) => error.message,
              'message',
              contains('No transit stops found matching "Union Square"'),
            ),
          ),
        );
      },
    );

    test('scheduled-only rows produce a non-live board', () async {
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {'onestop_id': 's-1', 'stop_name': 'Central Station'},
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
            return _jsonResponse({
              'stops': [
                {
                  'stop_name': 'Central Station',
                  'departures': [
                    {
                      'trip': {
                        'route': {
                          'route_long_name': 'Line 1',
                          'agency': {'agency_name': 'Agency'},
                        },
                      },
                      'departure': {
                        'scheduled_utc': '2026-07-05T18:30:00Z',
                      },
                    },
                  ],
                },
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      final board = await client.fetch(
        const LiveDeparturesRequest.global(stopName: 'Central Station'),
      );

      expect(board.live, isFalse);
      expect(board.statusLabel, 'Scheduled');
    });

    test(
      'per-stop error on one of two stops still returns the other',
      () async {
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => DateTime.parse('2026-07-05T18:20:00Z'),
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v2/rest/stops') {
              return _jsonResponse({
                'stops': [
                  {'onestop_id': 's-bad', 'stop_name': 'Central Station'},
                  {'onestop_id': 's-good', 'stop_name': 'Central Station'},
                ],
              });
            }
            if (request.url.path == '/api/v2/rest/stops/s-bad/departures') {
              return http.Response('server error', 500);
            }
            if (request.url.path == '/api/v2/rest/stops/s-good/departures') {
              return _jsonResponse({
                'stops': [
                  {
                    'stop_name': 'Central Station',
                    'departures': [
                      {
                        'trip': {
                          'route': {
                            'route_long_name': 'Line 1',
                            'agency': {'agency_name': 'Agency'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:25:00Z',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        final board = await client.fetch(
          const LiveDeparturesRequest.global(stopName: 'Central Station'),
        );

        expect(board.departures, hasLength(1));
        expect(board.departures.single.destination, 'Line 1');
      },
    );

    test('all stops erroring throws the first error', () async {
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {'onestop_id': 's-1', 'stop_name': 'Central Station'},
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
            return http.Response('server error', 500);
          }
          return http.Response('not found', 404);
        }),
      );

      expect(
        client.fetch(
          const LiveDeparturesRequest.global(stopName: 'Central Station'),
        ),
        throwsA(
          isA<LiveDeparturesException>().having(
            (error) => error.message,
            'message',
            contains('500'),
          ),
        ),
      );
    });

    test(
      'caches boards within the TTL without re-hitting the network',
      () async {
        var now = DateTime.parse('2026-07-05T18:20:00Z');
        var departuresRequests = 0;
        final client = LiveDeparturesClient(
          transitlandApiKey: 'test-tl-key',
          now: () => now,
          httpClient: MockClient((request) async {
            if (request.url.path == '/api/v2/rest/stops') {
              return _jsonResponse({
                'stops': [
                  {'onestop_id': 's-1', 'stop_name': 'Central Station'},
                ],
              });
            }
            if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
              departuresRequests += 1;
              return _jsonResponse({
                'stops': [
                  {
                    'stop_name': 'Central Station',
                    'departures': [
                      {
                        'trip': {
                          'route': {
                            'route_long_name': 'Line 1',
                            'agency': {'agency_name': 'Agency'},
                          },
                        },
                        'departure': {
                          'estimated_utc': '2026-07-05T18:30:00Z',
                        },
                      },
                    ],
                  },
                ],
              });
            }
            return http.Response('not found', 404);
          }),
        );

        await client.fetch(
          const LiveDeparturesRequest.global(stopName: 'Central Station'),
        );
        await client.fetch(
          const LiveDeparturesRequest.global(stopName: 'Central Station'),
        );
        now = now.add(const Duration(seconds: 61));
        await client.fetch(
          const LiveDeparturesRequest.global(stopName: 'Central Station'),
        );

        expect(departuresRequests, 2);
      },
    );
  });

  group('Transitland soft deadline', () {
    Map<String, Object?> departuresPayload(String stopName) => {
      'stops': [
        {
          'stop_name': stopName,
          'departures': [
            {
              'trip': {
                'trip_headsign': 'Uptown',
                'route': {
                  'route_short_name': 'A',
                  'agency': {'agency_name': 'City Transit'},
                },
              },
              'departure': {'estimated_utc': '2026-07-05T18:30:00Z'},
            },
          ],
        },
      ],
    };

    test('renders the responsive platform instead of waiting for a '
        'straggler in the same group', () async {
      final gate = Completer<void>();
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        transitlandSoftDeadline: const Duration(milliseconds: 50),
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {
                  'onestop_id': 's-slow',
                  'stop_name': 'Central Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.0001],
                  },
                },
                {
                  'onestop_id': 's-fast',
                  'stop_name': 'Central Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.0002],
                  },
                },
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-slow/departures') {
            await gate.future;
            return _jsonResponse(departuresPayload('Central Station'));
          }
          if (request.url.path == '/api/v2/rest/stops/s-fast/departures') {
            return _jsonResponse(departuresPayload('Central Station'));
          }
          return http.Response('not found', 404);
        }),
      );

      final board = await client.fetch(
        const LiveDeparturesRequest.global(lat: 37, lng: -122),
      );

      expect(board.station, 'Central Station');
      expect(board.departures, hasLength(1));
      gate.complete();
    });

    test('straggler completion replaces the cached partial board within '
        'the TTL', () async {
      final gate = Completer<void>();
      var slowRequests = 0;
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        transitlandSoftDeadline: const Duration(milliseconds: 50),
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {
                  'onestop_id': 's-slow',
                  'stop_name': 'Central Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.0001],
                  },
                },
                {
                  'onestop_id': 's-fast',
                  'stop_name': 'Central Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.0002],
                  },
                },
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-slow/departures') {
            slowRequests += 1;
            await gate.future;
            return _jsonResponse(departuresPayload('Central Station'));
          }
          if (request.url.path == '/api/v2/rest/stops/s-fast/departures') {
            return _jsonResponse(departuresPayload('Central Station'));
          }
          return http.Response('not found', 404);
        }),
      );

      const request = LiveDeparturesRequest.global(lat: 37, lng: -122);
      final partial = await client.fetch(request);
      expect(partial.departures, hasLength(1), reason: 'soft partial board');

      // The straggler settles; its rows must replace the cached partial
      // board so the next poll (well within the 60s TTL) serves them
      // without a new probe fan-out.
      gate.complete();
      await Future<void>.delayed(Duration.zero);

      final refreshed = await client.fetch(request);
      expect(refreshed.departures, hasLength(2));
      expect(slowRequests, 1, reason: 'no re-probe; rebuilt from results');
    });

    test('a farther group never wins while the nearest group is still '
        'resolving', () async {
      final gate = Completer<void>();
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        transitlandSoftDeadline: const Duration(milliseconds: 50),
        now: () => DateTime.parse('2026-07-05T18:20:00Z'),
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {
                  'onestop_id': 's-near',
                  'stop_name': 'Near Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.0001],
                  },
                },
                {
                  'onestop_id': 's-far',
                  'stop_name': 'Far Station',
                  'geometry': {
                    'coordinates': [-122.0, 37.01],
                  },
                },
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-near/departures') {
            await gate.future;
            return _jsonResponse(departuresPayload('Near Station'));
          }
          if (request.url.path == '/api/v2/rest/stops/s-far/departures') {
            return _jsonResponse(departuresPayload('Far Station'));
          }
          return http.Response('not found', 404);
        }),
      );

      // The nearest group's only probe resolves well after the soft
      // deadline; the fetch must wait for it rather than let the farther
      // group jump the queue.
      unawaited(
        Future<void>.delayed(
          const Duration(milliseconds: 150),
        ).then((_) => gate.complete()),
      );
      final board = await client.fetch(
        const LiveDeparturesRequest.global(lat: 37, lng: -122),
      );

      expect(board.station, 'Near Station');
    });
  });

  group('LiveDeparturesClient request de-duplication', () {
    test('concurrent fetches for the same board share one request', () async {
      var stopsRequests = 0;
      final gate = Completer<void>();
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            return _jsonResponse({
              'stops': [
                {'onestop_id': 's-1', 'stop_name': 'Central Station'},
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
            stopsRequests += 1;
            await gate.future;
            return _jsonResponse({
              'stops': [
                {
                  'stop_name': 'Central Station',
                  'departures': [
                    {
                      'trip': {
                        'route': {
                          'route_long_name': 'Line 1',
                          'agency': {'agency_name': 'Agency'},
                        },
                      },
                      'departure': {
                        'estimated_utc': '2126-07-05T18:30:00Z',
                      },
                    },
                  ],
                },
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      const request = LiveDeparturesRequest.global(
        stopName: 'Central Station',
      );
      final first = client.fetch(request);
      final second = client.fetch(request);
      gate.complete();

      final boards = await Future.wait([first, second]);
      expect(boards[0], same(boards[1]));
      expect(stopsRequests, 1);
    });

    test('concurrent discovery lookups share one request', () async {
      var stopsRequests = 0;
      final gate = Completer<void>();
      final client = LiveDeparturesClient(
        key511: 'test-511-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/transit/stops') {
            stopsRequests += 1;
            await gate.future;
            return _jsonResponse({
              'Contents': {
                'dataObjects': {
                  'ScheduledStopPoint': [
                    {
                      'id': '15184',
                      'Name': 'Market St & 7th St',
                    },
                  ],
                },
              },
            });
          }
          return http.Response('not found', 404);
        }),
      );

      final first = client.stopsForAgency('SF');
      final second = client.stopsForAgency('SF');
      gate.complete();

      final stops = await Future.wait([first, second]);
      expect(stops[0], same(stops[1]));
      expect(stopsRequests, 1);
    });

    test('a failed board fetch is not cached and retries', () async {
      var requests = 0;
      final client = LiveDeparturesClient(
        transitlandApiKey: 'test-tl-key',
        httpClient: MockClient((request) async {
          if (request.url.path == '/api/v2/rest/stops') {
            requests += 1;
            if (requests == 1) return http.Response('server error', 500);
            return _jsonResponse({
              'stops': [
                {'onestop_id': 's-1', 'stop_name': 'Central Station'},
              ],
            });
          }
          if (request.url.path == '/api/v2/rest/stops/s-1/departures') {
            return _jsonResponse({
              'stops': [
                {
                  'stop_name': 'Central Station',
                  'departures': [
                    {
                      'trip': {
                        'route': {
                          'route_long_name': 'Line 1',
                          'agency': {'agency_name': 'Agency'},
                        },
                      },
                      'departure': {
                        'estimated_utc': '2126-07-05T18:30:00Z',
                      },
                    },
                  ],
                },
              ],
            });
          }
          return http.Response('not found', 404);
        }),
      );

      const request = LiveDeparturesRequest.global(
        stopName: 'Central Station',
      );
      await expectLater(
        client.fetch(request),
        throwsA(isA<LiveDeparturesException>()),
      );
      final board = await client.fetch(request);
      expect(board.station, 'Central Station');
    });
  });
}

http.Response _jsonResponse(
  Object body, {
  bool prefixBom = false,
}) {
  final json = jsonEncode(body);
  if (!prefixBom) return http.Response(json, 200);
  return http.Response.bytes(utf8.encode('\uFEFF$json'), 200);
}

Map<String, Object?> _siri(List<Map<String, Object?>> visits) {
  return {
    'ServiceDelivery': {
      'StopMonitoringDelivery': {
        'MonitoredStopVisit': visits,
      },
    },
  };
}

Map<String, Object?> _visit({
  required String line,
  required String publishedLine,
  required String destination,
  required String stopName,
  String? expectedDeparture,
  String? expectedArrival,
  String? aimedDeparture,
  String? aimedArrival,
}) {
  final call = <String, Object?>{
    'StopPointName': stopName,
    'ExpectedDepartureTime': expectedDeparture,
    'ExpectedArrivalTime': expectedArrival,
    'AimedDepartureTime': aimedDeparture,
    'AimedArrivalTime': aimedArrival,
  }..removeWhere((_, value) => value == null);

  return {
    'MonitoredVehicleJourney': {
      'LineRef': line,
      'PublishedLineName': publishedLine,
      'DestinationName': destination,
      'MonitoredCall': call,
    },
  };
}

String _lineForStopCode(String? stopCode) {
  return switch (stopCode) {
    '15239' || '15240' => 'N',
    '17166' || '17397' => 'T',
    '17405' => '91',
    _ => 'N',
  };
}
