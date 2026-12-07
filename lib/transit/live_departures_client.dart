import 'dart:async';

import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_models.dart';
import 'package:bayhop/transit/transitland_departures.dart';
import 'package:bayhop/util/async_cache.dart';
import 'package:bayhop/util/http_json.dart' as http_json;
import 'package:bayhop/util/json.dart' as j;
import 'package:http/http.dart' as http;

typedef LiveDeparture = TransitDeparture;
typedef BartDeparturesClient = LiveDeparturesClient;
typedef BartDeparturesException = LiveDeparturesException;
typedef _Ex = LiveDeparturesException;
typedef _Req = LiveDeparturesRequest;
typedef _Q = Map<String, String>;
typedef _Siri = (DateTime, String, String);

enum LiveDeparturesSource { bart, sf511, global }

class LiveDeparturesRequest {
  const LiveDeparturesRequest.bart({
    required this.stationAbbr,
    this.stationName,
  }) : source = LiveDeparturesSource.bart,
       agency = null,
       agencyName = null,
       stopCode = null,
       stopName = null,
       lineFilter = null,
       lat = null,
       lng = null,
       radiusMeters = null;
  const LiveDeparturesRequest.sf511({
    this.agency,
    this.agencyName,
    this.stopCode,
    this.stopName,
    this.lineFilter,
  }) : source = LiveDeparturesSource.sf511,
       stationAbbr = null,
       stationName = null,
       lat = null,
       lng = null,
       radiusMeters = null;
  const LiveDeparturesRequest.global({
    this.stopName,
    this.lat,
    this.lng,
    this.radiusMeters,
    this.lineFilter,
  }) : source = LiveDeparturesSource.global,
       stationAbbr = null,
       stationName = null,
       agency = null,
       agencyName = null,
       stopCode = null;
  factory LiveDeparturesRequest.fromJson(j.JsonObject m) {
    final src = _k(_ne(m['source']));
    final abbr = _ne(m['stationAbbr']);
    final stName = _ne(m['stationName']);
    final ag = _ne(m['agency']);
    final agName = _ne(m['agencyName']);
    final code = _ne(m['stopCode']);
    final stop = _ne(m['stopName']);
    final lat = j.nullableDouble(m['lat']);
    final lng = j.nullableDouble(m['lng']);
    final geo = (lat != null && lng != null) || stop != null;
    final has511Hint = ag != null || agName != null || code != null;
    return src == 'global' ||
            (src.isEmpty &&
                abbr == null &&
                stName == null &&
                !has511Hint &&
                geo)
        ? LiveDeparturesRequest.global(
            stopName: stop,
            lat: lat,
            lng: lng,
            radiusMeters: j.nullableDouble(m['radiusMeters']),
            lineFilter: _ne(m['lineFilter']),
          )
        : src == '511' ||
              (abbr == null && stName == null && (ag != null || agName != null))
        ? LiveDeparturesRequest.sf511(
            agency: ag,
            agencyName: agName,
            stopCode: code,
            stopName: stop,
            lineFilter: _ne(m['lineFilter']),
          )
        : LiveDeparturesRequest.bart(
            stationAbbr: abbr ?? stName ?? 'EMBR',
            stationName: stName,
          );
  }
  final LiveDeparturesSource source;
  final String? stationAbbr;
  final String? stationName;
  final String? agency;
  final String? agencyName;
  final String? stopCode;
  final String? stopName;
  final String? lineFilter;
  final double? lat;
  final double? lng;
  final double? radiusMeters;
  String get cacheKey =>
      '${source.name}|${_k(stationAbbr)}|${_k(stationName)}|${_k(agency)}|'
      '${_k(agencyName)}|${_k(stopCode)}|${_k(stopName)}|${_k(lineFilter)}|'
      '${lat?.toStringAsFixed(4) ?? ''}|${lng?.toStringAsFixed(4) ?? ''}|'
      '${radiusMeters?.toStringAsFixed(0) ?? ''}';
}

class LiveDepartureBoard {
  const LiveDepartureBoard({
    required this.station,
    required this.departures,
    this.live = true,
    this.sourceLabel = 'BART',
    this.fetchedAt,
    this.statusLabel,
  });
  final String station;
  final String sourceLabel;
  final List<LiveDeparture> departures;
  final bool live;
  final DateTime? fetchedAt;
  final String? statusLabel;
}

class TransitAgencyInfo {
  const TransitAgencyInfo({
    required this.id,
    required this.name,
    required this.monitored,
  });
  final String id;
  final String name;
  final bool monitored;
}

class TransitRouteInfo {
  const TransitRouteInfo({
    required this.id,
    required this.label,
    required this.mode,
  });
  final String id;
  final String label;
  final String mode;
}

class TransitStopInfo {
  const TransitStopInfo({
    required this.code,
    required this.name,
    this.lineLabels = const [],
  });
  final String code;
  final String name;
  final List<String> lineLabels;
}

class LiveDeparturesException implements Exception {
  const LiveDeparturesException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LiveDeparturesClient {
  LiveDeparturesClient({
    http.Client? httpClient,
    this.bartApiKey = const String.fromEnvironment(
      'BART_API_KEY',
      defaultValue: defaultBartApiKey,
    ),
    this.key511 = const String.fromEnvironment('KEY_511'),
    this.transitlandApiKey = _envTl,
    this.proxyBaseUrl = const String.fromEnvironment('BART_PROXY_BASE_URL'),
    this.timeout = const Duration(seconds: 8),
    this.transitlandTimeout = const Duration(seconds: 25),
    this.transitlandSoftDeadline = const Duration(seconds: 7),
    this.cacheDuration = const Duration(seconds: 60),
    DateTime Function()? now,
  }) : _http = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _now = now ?? DateTime.now;
  final http.Client _http;
  final bool _ownsClient;
  final DateTime Function() _now;
  final String bartApiKey;
  final String key511;
  final String transitlandApiKey;
  final String proxyBaseUrl;
  final Duration timeout;
  final Duration transitlandTimeout;
  final Duration transitlandSoftDeadline;
  final Duration cacheDuration;
  var _closed = false;
  final _cacheGen = <String, int>{};
  KeyedAsyncCache<T> _c<T>([Duration? t]) => KeyedAsyncCache(ttl: t, now: _now);
  late final KeyedAsyncCache<LiveDepartureBoard> _depCache =
      _c<LiveDepartureBoard>(cacheDuration);
  late final KeyedAsyncCache<List<TransitAgencyInfo>> _agencies =
      _c<List<TransitAgencyInfo>>();
  late final KeyedAsyncCache<Map<String, TransitRouteInfo>> _routes =
      _c<Map<String, TransitRouteInfo>>();
  late final KeyedAsyncCache<List<TransitStopInfo>> _stops =
      _c<List<TransitStopInfo>>();

  Future<LiveDepartureBoard> fetch(LiveDeparturesRequest request) =>
      request.source == LiveDeparturesSource.bart
      ? fetchDepartures(request.stationAbbr ?? request.stationName ?? '')
      : _fetchWithCache(request);
  Future<LiveDepartureBoard> fetchDepartures(String stationAbbr) =>
      fetchBartDepartures(stationAbbr);
  Future<LiveDepartureBoard> fetchBartDepartures(String stationAbbr) =>
      _fetchWithCache(LiveDeparturesRequest.bart(stationAbbr: stationAbbr));
  Future<LiveDepartureBoard> fetch511Departures({
    String? agency,
    String? agencyName,
    String? stopCode,
    String? stopName,
    String? lineFilter,
  }) => _fetchWithCache(
    LiveDeparturesRequest.sf511(
      agency: agency,
      agencyName: agencyName,
      stopCode: stopCode,
      stopName: stopName,
      lineFilter: lineFilter,
    ),
  );
  Future<LiveDepartureBoard> _fetchWithCache(_Req req) {
    final key = req.cacheKey;
    return _depCache.fetch(key, () {
      final gen = _cacheGen[key] = (_cacheGen[key] ?? 0) + 1;
      final st = req.stationAbbr ?? req.stationName ?? '';
      return switch (req.source) {
        LiveDeparturesSource.bart => _fetchBart(st),
        LiveDeparturesSource.sf511 => _fetch511(req),
        LiveDeparturesSource.global => _fetchTl(req, key, gen),
      };
    });
  }

  Future<List<TransitAgencyInfo>> monitoredAgencies() {
    return _agencies.fetch('operators', () async {
      final out = <TransitAgencyInfo>[];
      for (final o in _objs(await _get511('operators'), 'operators,operator')) {
        final id = _f(o, 'id,operatorid,operator_id,agencyid').toUpperCase();
        if (id.isEmpty || _int511.contains(id)) continue;
        if (!j.boolean(_v(o, 'monitored'), fallback: false)) continue;
        final n = _f(o, 'name,operatorname,agencyname,title', id);
        out.add(TransitAgencyInfo(id: id, name: n, monitored: true));
      }
      return out.isEmpty ? _fail(_err511Ops) : out;
    });
  }

  Future<Map<String, TransitRouteInfo>> routesForAgency(String agency) async {
    final id = _ne(_agencyId(agency)) ?? _fail('511 agency is required');
    return _routes.fetch(id, () async {
      final d = await _get511('lines', {'operator_id': id});
      final out = <String, TransitRouteInfo>{};
      for (final o in _objs(d, 'lines,line,routes')) {
        final rid = _f(o, 'id,lineid,lineref,routeid,code');
        if (rid.isEmpty) continue;
        final l = _f(o, 'name,publiccode,publishedlinename,description', rid);
        final m = _f(o, 'transportmode,mode,routetype');
        final r = TransitRouteInfo(id: rid, label: l, mode: m);
        out[_norm(rid)] = out[_norm(l)] = r;
      }
      return out;
    });
  }

  Future<List<TransitStopInfo>> stopsForAgency(String agency) async {
    final id = _ne(_agencyId(agency)) ?? _fail('511 agency is required');
    return _stops.fetch(id, () async {
      final d = await _get511('stops', {'operator_id': id});
      final env = _v(j.map(_v(j.map(d), 'contents')), 'dataobjects');
      final out = <TransitStopInfo>[];
      for (final o in _objs(env ?? d, 'stops,stop,scheduledstoppoint')) {
        final c = _f(o, 'stopcode,code,id,stopid,stoppointref');
        if (c.isEmpty) continue;
        final n = _f(o, 'name,stopname,description,title', c);
        out.add(TransitStopInfo(code: c, name: n));
      }
      if (out.isEmpty) _fail('511 did not return stops for agency $id');
      return out;
    });
  }

  Future<LiveDepartureBoard> _fetchBart(String station) async {
    final abbr = resolveBartStation(station)?.abbr ?? _agencyId(station);
    if (abbr.length != 4) _fail('Invalid station "$station". $_errBart');
    if (abbr == 'OAKL') return _oakBoard;
    final d = j.map(await _getJson(_bartUri(abbr), 'BART API'));
    if (d.isEmpty) _fail('BART API returned invalid JSON');
    if (d['error'] case final Object e) _fail('$e');
    return (d['kind'] == 'departures' ? _proxy : _bart)(d, abbr, _now());
  }

  Future<LiveDepartureBoard> _fetch511(_Req req) async {
    if (key511.trim().isEmpty) _fail(_err511Key);
    final ag = await _resolveAgency(req);
    final rf = routesForAgency(ag.id).onError<_Ex>((_, _) => const {});
    final stops = await _resolveStops(ag.id, req);
    final routes = await rf;
    final at = _now();
    final visits = <j.JsonObject>[];
    String? err;
    for (final (d, e) in await Future.wait([
      for (final s in stops)
        _get511('StopMonitoring', {'agency': ag.id, 'stopcode': s.code})
            .then<(Object?, String?)>((d) => (d, null))
            .onError<_Ex>((e, _) => (null, e.message)),
    ])) {
      final del = j.map(j.map(d)['ServiceDelivery']);
      final smd = j.mapList(del['StopMonitoringDelivery']);
      final ec = [del[_ec], for (final n in smd) n[_ec]];
      if (e ?? _nestedMsg(ec, 'description') case final m?) {
        err ??= m;
      } else if (smd.isNotEmpty) {
        visits.addAll(j.mapList(smd.first['MonitoredStopVisit']));
      }
    }
    if (visits.isEmpty && err != null) _fail(err);
    final f = _norm(req.lineFilter ?? '');
    final deps = <LiveDeparture>[];
    String? visitStop;
    for (final visit in visits) {
      final mvj = j.map(visit['MonitoredVehicleJourney']);
      final call = j.map(mvj['MonitoredCall']);
      visitStop ??= _ne(_f(call, 'stoppointname'));
      final svc = _siriTime(call, at);
      if (svc == null) continue;
      final ref = _f(mvj, 'lineref');
      final pub = _f(mvj, 'publishedlinename');
      final rt = routes[_norm(ref)] ?? routes[_norm(pub)];
      final lineId = _lineId511(ag.id, ref, rt, pub);
      final ks = [ref, pub, rt?.id, rt?.label, lineId];
      if (f.isNotEmpty && !ks.any((v) => _norm(v ?? '') == f)) continue;
      final fb = pub.isEmpty ? 'Transit' : pub;
      deps.add(
        LiveDeparture(
          line: lineId,
          destination: _f(mvj, 'destinationname,directionname', fb),
          platform: _ns(_v(call, 'arrivalplatformname,platform')),
          minutes: _minsUntil(svc.$1, at),
          live: true,
          lineLabel: _ne(rt?.label) ?? _ne(pub) ?? ref,
          operatorName: ag.name,
          operatorId: ag.id,
          mode: rt?.mode,
          serviceTime: svc.$1,
          serviceTimeKind: svc.$2,
          timeStatusLabel: svc.$3,
        ),
      );
    }
    final stopLbl = {for (final s in stops) s.name}.take(2).join(' / ');
    if (deps.isEmpty) _fail('No live 511 departures found for $stopLbl');
    final st = stops.length == 1
        ? visitStop ?? stops.single.name
        : _ne(req.stopName) ?? stopLbl;
    return _board(st, deps, at, ag.name);
  }

  Future<LiveDepartureBoard> _fetchTl(_Req r, String key, int g) async {
    if (transitlandApiKey.trim().isEmpty) _fail(_errTlKey);
    final groups = await _tlGroups(r);
    if (groups.isEmpty) {
      final l = j.trimmedString(r.stopName);
      final w = l.isEmpty ? 'near the requested location' : 'matching "$l"';
      _fail('No transit stops found $w');
    }
    final keys = groups.expand((g) => g.map((s) => s.key)).take(16).toSet();
    final at = _now();
    final res = <String, Object>{};
    final lf = r.lineFilter;
    TransitlandBoard parse(Object? d) =>
        parseTransitlandDepartureBoard(d, fetchedAt: at, lineFilter: lf);
    final all = Future.wait([
      for (final k in keys)
        _tl('/stops/$k/departures', _tlDepQ, 'departures', transitlandTimeout)
            .then<Object>(parse)
            .onError<_Ex>((e, _) => e.message)
            .then((v) => res[k] = v),
    ]);
    LiveDepartureBoard? scan({required bool strict}) {
      for (final grp in groups) {
        final deps = <LiveDeparture>[];
        String? st;
        String? ag;
        var done = true;
        for (final s in grp) {
          if (!keys.contains(s.key)) continue;
          final v = res[s.key];
          if (v == null) done = false;
          if (v is! TransitlandBoard) continue;
          deps.addAll(v.departures);
          st ??= v.stationName ?? s.name;
          ag ??= v.agencyName;
        }
        if (deps.isEmpty) {
          if (!done && !strict) return null;
          continue;
        }
        final live = deps.any((d) => d.live);
        final name = _ne(st) ?? _ne(r.stopName) ?? 'Nearby stop';
        final src = ag ?? 'Transitland';
        return _board(name, deps, at, src, live, live ? null : 'Scheduled');
      }
      return null;
    }

    final dl = Completer<void>();
    final tm = Timer(transitlandSoftDeadline, dl.complete);
    try {
      await Future.any<Object?>([all, dl.future]);
    } finally {
      tm.cancel();
    }
    if (scan(strict: false) case final soft?) {
      if (res.length < keys.length) {
        all.then<void>((_) {
          if (_closed || _cacheGen[key] != g) return;
          _depCache.invalidate(key);
          final f = scan(strict: true);
          if (f != null) _depCache.fetch(key, () async => f).ignore();
        }).ignore();
      }
      return soft;
    }
    await all;
    if (scan(strict: true) case final b?) return b;
    for (final s in groups.first) {
      if (res[s.key] case final String e) _fail(e);
    }
    final l = groups.first.first.name;
    _fail('No upcoming departures found${l.isEmpty ? '' : ' near $l'}');
  }

  Future<List<List<TransitlandStop>>> _tlGroups(_Req r) async {
    final name = j.trimmedString(r.stopName);
    final lat = r.lat;
    final lng = r.lng;
    if (lat != null && lng != null) {
      final reqR = (r.radiusMeters ?? 1000).clamp(100, 10000).round();
      for (final rad in [if (name.isEmpty && reqR > 400) 400, reqR]) {
        final rr = '$rad';
        final q = {'lat': '$lat', 'lon': '$lng', 'radius': rr, 'limit': '100'};
        final m = selectTransitlandStopGroups(
          parseTransitlandStops(await _tl('/stops', q, 'stops')),
          stopName: name,
          requireNameMatch: name.isNotEmpty,
          nearLat: lat,
          nearLng: lng,
          maxGroups: name.isEmpty ? 10 : 3,
          maxStopsPerGroup: name.isEmpty ? 2 : 3,
        );
        if (m.isNotEmpty) return m;
      }
    }
    if (name.isEmpty) return const [];
    final q = {'search': name, 'limit': '10'};
    return selectTransitlandStopGroups(
      parseTransitlandStops(await _tl('/stops', q, 'stop search')),
      stopName: name,
      nearLat: lat,
      nearLng: lng,
      maxDistanceMeters: lat != null && lng != null ? 25000 : null,
    );
  }

  Future<Object?> _get511(String path, [_Q q = const {}]) {
    if (key511.trim().isEmpty) _fail(_err511Key);
    final p = {'api_key': key511, ...q, 'format': 'json'};
    return _getJson(Uri.https('api.511.org', '/transit/$path', p), '511 $path');
  }

  Future<Object?> _tl(String p, _Q q, String s, [Duration? t]) {
    final m = {'apikey': transitlandApiKey, ...q};
    final u = Uri.https('api.transit.land', '/api/v2/rest$p', m);
    return _getJson(u, 'Transitland $s', t);
  }

  Uri _bartUri(String abbr) {
    final b = proxyBaseUrl.trim();
    if (b.isNotEmpty) {
      if (b.endsWith('=') || b.endsWith('/')) return Uri.parse('$b$abbr');
      final u = Uri.parse(b);
      final qp = {...u.queryParameters, 'station': abbr};
      return u.replace(queryParameters: qp);
    }
    final k = _ne(bartApiKey) ?? defaultBartApiKey;
    final q = {'cmd': 'etd', 'orig': abbr, 'key': k, 'json': 'y'};
    return Uri.https('api.bart.gov', '/api/etd.aspx', q);
  }

  Future<Object?> _getJson(Uri uri, String svc, [Duration? t]) async {
    try {
      return await http_json.fetchJson(
        send: () => _http.get(uri),
        timeout: t ?? timeout,
        onErrorResponse: (r) => _Ex('$svc HTTP ${r.statusCode}'),
        onEmptyBody: () => _Ex('$svc returned an empty body'),
      );
    } on Object catch (e) {
      if (e is _Ex) rethrow;
      _fail(switch (e) {
        TimeoutException() => '$svc timed out',
        FormatException() => '$svc returned invalid JSON',
        _ => '$svc request failed: $e',
      });
    }
  }

  LiveDepartureBoard _proxy(j.JsonObject m, String abbr, DateTime fetchedAt) {
    final at = _dt(m['fetchedAt']) ?? fetchedAt;
    final deps = [for (final d in j.mapList(m['list'])) ?_bartDep(d, at)];
    final st = j.string(m['station'], abbr);
    final src = j.string(m['sourceLabel'], 'BART');
    final live = j.boolean(m['live'], fallback: true);
    return _board(st, deps, at, src, live, _ns(m['statusLabel']));
  }

  LiveDepartureBoard _bart(j.JsonObject json, String abbr, DateTime at) {
    final root = j.map(json['root']);
    final msg = root['message'];
    if (_nestedMsg(msg, 'error') case final err?) _fail(err);
    String warn(String fb) => _nestedMsg(msg, 'warning') ?? fb;
    final stations = j.mapList(root['station']);
    if (stations.isEmpty) _fail(warn('No BART station in response'));
    final deps = [
      for (final etd in j.mapList(stations.first['etd']))
        for (final est in j.mapList(etd['estimate']))
          ?_bartDep({
            'line': bartColorLineIds[j.string(est['color']).toUpperCase()],
            'dest': j.string(etd['destination'], 'Train'),
            'plat': est['platform'],
            'mins': est['minutes'],
            'operatorName': 'BART',
          }, at),
    ];
    if (deps.isEmpty) _fail(warn('No trains reported here right now'));
    return _board(j.string(stations.first['name'], abbr), deps, at);
  }

  LiveDeparture? _bartDep(j.JsonObject d, DateTime at) {
    final svc = _dt(d['serviceTime']);
    final k = _ns(d['serviceTimeKind']);
    final ok = svc != null && _k(k) != _relK && at.difference(svc) <= _grace;
    final mins = ok ? _minsUntil(svc, at) : _minutes(d['mins']);
    if (mins == null) return null;
    return LiveDeparture.fromJson({
      ...d,
      'dest': j.string(d['dest'], 'Transit'),
      'mins': mins,
      'live': j.boolean(d['live'], fallback: true),
      'serviceTime': ok ? svc : at.add(Duration(minutes: mins)),
      'serviceTimeKind': ok ? k : 'RelativeDepartureMinutes',
      'timeStatusLabel': ok ? d['timeStatusLabel'] : 'BART estimate',
    });
  }

  Future<TransitAgencyInfo> _resolveAgency(_Req req) async {
    final id = _agencyId(req.agency ?? '');
    if (id.isNotEmpty) {
      try {
        for (final c in await monitoredAgencies()) {
          if (c.id.toUpperCase() == id) return c;
        }
      } on _Ex {
        /* fallback to known agency id */
      }
      final n = _ne(req.agencyName) ?? id;
      return TransitAgencyInfo(id: id, name: n, monitored: true);
    }
    final n = j.trimmedString(req.agencyName);
    if (n.isEmpty) _fail('511 agency or agencyName $_req511');
    final q = _norm(n);
    final all = await monitoredAgencies();
    final m = all.where((c) => _norm(c.name) == q || _norm(c.id) == q).toList();
    if (m.length == 1) return m.single;
    _fail('511 agency "$n" ${m.length > 1 ? 'is ambiguous' : 'was not found'}');
  }

  Future<List<TransitStopInfo>> _resolveStops(String ag, _Req r) async {
    final c = j.trimmedString(r.stopCode);
    final n = j.trimmedString(r.stopName);
    final cn = n.isEmpty ? c : n;
    if (c.isNotEmpty) return [TransitStopInfo(code: c, name: cn)];
    if (n.isEmpty) _fail('511 stopCode or stopName $_req511');
    if (ag == 'SF' && _sf4thAliases.contains(',${_norm(n)},')) {
      final f = _norm(r.lineFilter ?? '');
      bool ok(TransitStopInfo s) => s.lineLabels.any((l) => _norm(l) == f);
      final out = f.isEmpty ? _sf4thStops : _sf4thStops.where(ok).toList();
      return out.isEmpty ? _sf4thStops : out;
    }
    final q = _normStop(n);
    final all = await stopsForAgency(ag);
    bool eq(TransitStopInfo s) =>
        _normStop(s.name) == q || _norm(s.code) == _norm(n);
    final ex = all.where(eq);
    final codes = {for (final s in ex) s.code};
    if (codes.length == 1) return [ex.first];
    if (codes.length > 1) _fail('511 stop "$n" is ambiguous');
    if (q.length >= 3) {
      final plats = <String, TransitStopInfo>{};
      for (final s in all) {
        final sn = _normStop(s.name);
        if (sn.contains(q) && sn.contains('station')) plats[s.code] = s;
      }
      if (plats.length > 4) _fail('511 stop "$n" is ambiguous');
      if (plats.isNotEmpty) return plats.values.toList();
    }
    _fail('511 stop "$n" was not found');
  }

  void close() {
    _closed = true;
    if (_ownsClient) _http.close();
  }
}

Never _fail(String m) => throw _Ex(m);
const _envTl = String.fromEnvironment('TRANSITLAND_API_KEY');
const _err511Ops = '511 did not return any monitored transit agencies';
const _ec = 'ErrorCondition';
const String _oak = oakAirportConnectorLineId;
const _relK = 'relativedepartureminutes';
const _grace = Duration(minutes: 2);
const _tlDepQ = {'next': '3600', 'limit': '10'};
const _int511 = {'5E', '5F', '5O', '5S'};
const _errBart = 'Use a known BART station name or four-letter abbreviation.';
const _req511 = 'is required for live departures';
const _err511Key =
    'KEY_511 is required for 511 live departures. Run with '
    '--dart-define=KEY_511=your_511_token.';
const _errTlKey =
    'TRANSITLAND_API_KEY is required for live departures outside the Bay Area. '
    'Get a free key at transit.land and run with '
    '--dart-define=TRANSITLAND_API_KEY=your_key.';
final _oakBoard = LiveDepartureBoard(
  station: 'Oakland Airport',
  live: false,
  departures: [
    for (final m in const [3, oakAirportConnectorMinutes, 15])
      LiveDeparture(line: _oak, destination: 'Coliseum', minutes: m),
  ],
);
LiveDepartureBoard _board(
  String st,
  List<LiveDeparture> deps,
  DateTime at, [
  String src = 'BART',
  bool live = true,
  String? status,
]) => LiveDepartureBoard(
  station: st,
  departures: (deps..sort((a, b) => a.minutes.compareTo(b.minutes)))
      .take(8)
      .toList(),
  sourceLabel: src,
  live: live,
  fetchedAt: at,
  statusLabel: status,
);
List<j.JsonObject> _objs(Object? data, String keys) {
  if (data is List) return j.mapList(data);
  final root = j.map(data);
  for (final k in keys.split(',')) {
    if (j.mapList(_v(root, k)) case final l when l.isNotEmpty) return l;
  }
  return root.isEmpty ? const [] : [root];
}

String _lineId511(String ag, String ref, TransitRouteInfo? rt, String pub) {
  final k = ref.toUpperCase();
  if (ag == 'SF' && muniMetroLineIds[k] != null) return muniMetroLineIds[k]!;
  if (ag == 'CT') return 'caltrain';
  if (ag == 'BA' && bartColorLineIds[k] != null) return bartColorLineIds[k]!;
  final m = '${rt?.mode ?? ''} $pub ${rt?.label ?? ''}'.toLowerCase();
  if (m.contains('ferry')) return regionalFerryLineId;
  if (RegExp('rail|train|subway|metro').hasMatch(m)) return regionalRailLineId;
  if (RegExp('bus|coach').hasMatch(m)) return regionalBusLineId;
  return regionalTransitLineId;
}

String? _nestedMsg(Object? v, String key) {
  if (v is Map) {
    for (final e in v.entries) {
      if (e.key.toString().toLowerCase() == key) return _ne(_msgText(e.value));
      if (_nestedMsg(e.value, key) case final n?) return n;
    }
  } else if (v is List) {
    for (final x in v) {
      if (_nestedMsg(x, key) case final n?) return n;
    }
  }
  return null;
}

String _msgText(Object? v) => switch (v) {
  null => '',
  final String s => s.trim(),
  final Map<Object?, Object?> m => _msgText(m.values.toList()),
  final List<Object?> l => l.map(_msgText).where((s) => s.isNotEmpty).join(' '),
  _ => '$v'.trim(),
};
Object? _v(j.JsonObject m, String keys) {
  final lower = <String, Object?>{
    for (final e in m.entries) e.key.toLowerCase(): e.value,
  };
  for (final k in keys.split(',')) {
    final val = lower[k];
    if (val != null) return val;
  }
  return null;
}

String _f(j.JsonObject m, String k, [String fb = '']) {
  final lower = <String, Object?>{
    for (final e in m.entries) e.key.toLowerCase(): e.value,
  };
  for (final key in k.split(',')) {
    final text = j.nullableTrimmedString(lower[key]);
    if (text != null) return text;
  }
  return fb;
}

String _normStop(String value) => _norm(
  value
      .toLowerCase()
      .replaceAll(RegExp(r'\bsf\b'), 'san francisco')
      .replaceAll(RegExp(r'\bst\b'), 'street'),
);
const _siri = 'ExpectedDeparture,ExpectedArrival,AimedDeparture,AimedArrival';
_Siri? _siriTime(j.JsonObject c, DateTime at) {
  for (final p in _siri.split(',')) {
    final k = '${p}Time';
    final t = _dt(_v(c, k.toLowerCase()));
    final st = p[0] == 'E' ? 'Expected' : 'Scheduled';
    if (t != null && at.difference(t) <= _grace) return (t, k, st);
  }
  return null;
}

const String? Function(Object?) _ns = j.nullableString;
const String? Function(Object?) _ne = j.nullableTrimmedString;
DateTime? _dt(Object? v) => DateTime.tryParse(j.trimmedString(v));
int _minsUntil(DateTime t, DateTime at) =>
    t.isAfter(at) ? (t.difference(at).inSeconds / 60).round() : 0;
int? _minutes(Object? v) => switch (v) {
  final num n => n.round(),
  final String s when s.trim().toLowerCase() == 'leaving' => 0,
  final String s => int.tryParse(s.trim()),
  _ => null,
};
String _k(String? v) => (v ?? '').trim().toLowerCase();
String _agencyId(String v) => _norm(v).toUpperCase();
String _norm(String v) => v.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
const _sf4thAliases =
    ',4thandking,4thking,4thstandkingst,kingstand4thst,'
    '4thandkingcaltrain,sanfranciscocaltrain,sfcaltrain,';
const _sf4thTable = '''
15239|King St & 4th St|N,N Judah
15240|King St & 4th St|N,N Judah
17166|4th St & King St|T,T Third
17397|4th St & King St|T,T Third
17405|4th St & King St|91,TBUS
''';
final List<TransitStopInfo> _sf4thStops = [
  for (final r in _sf4thTable.trim().split('\n'))
    if (r.split('|') case [final c, final n, final l])
      TransitStopInfo(code: c, name: n, lineLabels: l.split(',')),
];
