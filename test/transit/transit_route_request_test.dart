import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('builds an ordered route request from saved stops', () {
    const stops = [
      ItineraryStop(localId: 'stop-1', title: 'Coffee'),
      ItineraryStop(localId: 'stop-2', title: 'Museum'),
    ];

    final query = transitRouteRequestFor(stops)!;
    expect(query, contains('Route this saved itinerary in order'));
    expect(query, contains('Coffee'));
    expect(query, contains('Museum'));
    expect(query, contains('eligible Google Maps POI markers'));
  });

  test('returns null for empty itineraries', () {
    expect(transitRouteRequestFor(const []), isNull);
  });
}
