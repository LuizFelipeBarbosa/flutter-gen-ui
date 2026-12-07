import 'package:bayhop/directions/directions_models.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/location/location_point.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/util/json.dart' as j;

/// A read-only grounding tool that the LLM can invoke before rendering A2UI.
class GenUiTool {
  const GenUiTool({
    required this.definition,
    required this.execute,
    required this.statusLabel,
  });

  final ModelToolDefinition definition;
  final String Function(Map<String, Object?> args) statusLabel;
  final Future<Map<String, Object?>> Function(Map<String, Object?> args)
  execute;
}

/// Builds BayHop's live grounding tools backed by existing injectable clients.
List<GenUiTool> buildBayHopGenUiTools({
  GooglePlacesClient? placesClient,
  TransitRouteClient? routeClient,
  DirectionsClient? directionsClient,
  LiveDeparturesClient? liveDeparturesClient,
  DateTime Function()? now,
}) {
  final clock = now ?? DateTime.now;
  return [
    if (placesClient != null) _searchPlacesTool(placesClient),
    if (routeClient != null || directionsClient != null)
      _checkTransitRouteTool(
        placesClient: placesClient,
        routeClient: routeClient,
        directionsClient: directionsClient,
        now: clock,
      ),
    if (liveDeparturesClient != null) _liveDeparturesTool(liveDeparturesClient),
  ];
}

GenUiTool _searchPlacesTool(GooglePlacesClient client) => GenUiTool(
  definition: const ModelToolDefinition(
    name: 'search_places',
    description:
        'Search real venues, landmarks, cafes, museums, or restaurants via '
        'Google Places to get real names, ratings, price levels, open status, '
        'accessibility, and coordinates before building UI.',
    parameters: {
      'type': 'object',
      'properties': {
        'query': {
          'type': 'string',
          'description': 'Search query including city name.',
        },
        'includedType': {
          'type': 'string',
          'description':
              'Optional Google Place type (cafe, museum, park, etc.).',
        },
        'maxResults': {
          'type': 'integer',
          'description': 'Number of results (1-6, default 4).',
        },
        'openNow': {
          'type': 'boolean',
          'description': 'Whether to restrict to currently open places.',
        },
      },
      'required': ['query'],
    },
  ),
  statusLabel: (args) {
    final q = j.nullableTrimmedString(args['query']);
    return q == null ? 'Searching live places…' : 'Searching "$q"…';
  },
  execute: (args) async {
    final query = j.trimmedString(args['query']);
    if (query.isEmpty) {
      return {'status': 'unavailable', 'reason': 'Empty query.'};
    }
    final max = j.integer(args['maxResults'], fallback: 4).clamp(1, 6);
    final openNow = args['openNow'] is bool ? args['openNow']! as bool : null;
    final results = await client.searchText(
      query: query,
      maxResultCount: max,
      includedType: j.nullableTrimmedString(args['includedType']),
      openNow: openNow,
    );
    return {
      'status': 'ok',
      'places': [
        for (final p in results)
          {
            'name': p.displayName,
            if (p.formattedAddress != null) 'address': p.formattedAddress,
            if (p.rating != null) 'rating': p.rating,
            if (p.userRatingCount != null) 'ratingCount': p.userRatingCount,
            if (p.priceLabel != null) 'price': p.priceLabel,
            if (p.openNow != null) 'openNow': p.openNow,
            if (p.wheelchairAccessibleEntrance != null)
              'wheelchairAccessible': p.wheelchairAccessibleEntrance,
            if (p.latitude != null) 'lat': p.latitude,
            if (p.longitude != null) 'lng': p.longitude,
            if (p.types.isNotEmpty) 'types': p.types.take(3).toList(),
          },
      ],
    };
  },
);

GenUiTool _checkTransitRouteTool({
  required DateTime Function() now,
  GooglePlacesClient? placesClient,
  TransitRouteClient? routeClient,
  DirectionsClient? directionsClient,
}) => GenUiTool(
  definition: const ModelToolDefinition(
    name: 'check_transit_route',
    description:
        'Check real transit travel time, transfers, lines, and fare between '
        'two places or coordinates.',
    parameters: {
      'type': 'object',
      'properties': {
        'originQuery': {'type': 'string'},
        'destinationQuery': {'type': 'string'},
        'originLat': {'type': 'number'},
        'originLng': {'type': 'number'},
        'destinationLat': {'type': 'number'},
        'destinationLng': {'type': 'number'},
      },
      'required': ['originQuery', 'destinationQuery'],
    },
  ),
  statusLabel: (args) {
    final dest = j.nullableTrimmedString(args['destinationQuery']);
    return dest == null
        ? 'Checking transit route…'
        : 'Checking transit to $dest…';
  },
  execute: (args) async {
    Future<LocationCoordinate?> resolve(
      String? q,
      double? lat,
      double? lng,
    ) async {
      if (lat != null && lng != null) {
        final c = LocationCoordinate(latitude: lat, longitude: lng);
        if (c.isValid) return c;
      }
      if (q == null || q.isEmpty || placesClient == null) return null;
      final hits = await placesClient.searchText(query: q, maxResultCount: 1);
      final p = hits.firstOrNull;
      if (p?.latitude == null || p?.longitude == null) return null;
      final c = LocationCoordinate(
        latitude: p!.latitude!,
        longitude: p.longitude!,
      );
      return c.isValid ? c : null;
    }

    final oQ = j.nullableTrimmedString(args['originQuery']);
    final dQ = j.nullableTrimmedString(args['destinationQuery']);
    final coords = await Future.wait([
      resolve(
        oQ,
        j.nullableDouble(args['originLat']),
        j.nullableDouble(args['originLng']),
      ),
      resolve(
        dQ,
        j.nullableDouble(args['destinationLat']),
        j.nullableDouble(args['destinationLng']),
      ),
    ]);
    final (origin, dest) = (coords[0], coords[1]);
    if (origin == null || dest == null) {
      return {
        'status': 'unavailable',
        'reason': 'Could not resolve origin or destination coordinates.',
      };
    }

    if (routeClient != null) {
      final r = await routeClient.fetchBestRoute(
        origin: origin,
        destination: dest,
        departureTime: now(),
        originName: oQ ?? 'Origin',
        destinationName: dQ ?? 'Destination',
      );
      return {
        'status': 'ok',
        'from': r.from,
        'to': r.to,
        'depart': r.departClock,
        'arrive': r.arriveClock,
        'durationMinutes': r.durationMinutes,
        'changes': r.changes,
        if (r.fare.isNotEmpty) 'fare': r.fare,
        'legs': [
          for (final l in r.legs)
            {
              'type': l.type,
              'mins': l.durationMinutes,
              if (l.lineId.isNotEmpty) 'line': l.lineId,
              if (l.lineLabel.isNotEmpty) 'lineLabel': l.lineLabel,
              if (l.from.isNotEmpty) 'from': l.from,
              if (l.to.isNotEmpty) 'to': l.to,
            },
        ],
      };
    }

    final d = await directionsClient!.fetchRoute(
      origin: origin,
      destination: dest,
      mode: DirectionsTravelMode.transit,
      departureTime: now(),
    );
    return {
      'status': 'ok',
      'from': oQ ?? 'Origin',
      'to': dQ ?? 'Destination',
      'durationMinutes': d.durationMinutes,
      'distanceMeters': d.distanceMeters,
      if (d.fare.isNotEmpty) 'fare': d.fare,
    };
  },
);

GenUiTool _liveDeparturesTool(LiveDeparturesClient client) => GenUiTool(
  definition: const ModelToolDefinition(
    name: 'get_live_departures',
    description:
        'Fetch real-time upcoming departures from BART, 511 SF Bay, or global '
        'Transitland stops.',
    parameters: {
      'type': 'object',
      'properties': {
        'source': {
          'type': 'string',
          'enum': ['bart', '511', 'global'],
        },
        'stationAbbr': {'type': 'string'},
        'stationName': {'type': 'string'},
        'agency': {'type': 'string'},
        'stopCode': {'type': 'string'},
        'stopName': {'type': 'string'},
        'lat': {'type': 'number'},
        'lng': {'type': 'number'},
      },
      'required': ['source'],
    },
  ),
  statusLabel: (args) {
    final name =
        j.nullableTrimmedString(args['stationName']) ??
        j.nullableTrimmedString(args['stopName']) ??
        j.nullableTrimmedString(args['stationAbbr']);
    return name == null
        ? 'Checking live departures…'
        : 'Checking live departures at $name…';
  },
  execute: (args) async {
    final board = await client.fetch(LiveDeparturesRequest.fromJson(args));
    return {
      'status': 'ok',
      'station': board.station,
      'departures': [
        for (final dep in board.departures.take(8))
          {
            'line': dep.line,
            'destination': dep.destination,
            'minutes': dep.minutes,
            if (dep.platform != null) 'platform': dep.platform,
            if (dep.lineLabel != null) 'lineLabel': dep.lineLabel,
          },
      ],
    };
  },
);
