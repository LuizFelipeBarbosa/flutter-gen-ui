import 'dart:async';

import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:bayhop/util/json.dart' as j;
import 'package:flutter/material.dart';

class LiveTransitDeparturesBoard extends StatefulWidget {
  const LiveTransitDeparturesBoard({
    required this.request,
    this.displayName,
    this.client,
    super.key,
  });
  factory LiveTransitDeparturesBoard.fromJson(Map<String, Object?> json) {
    final req = LiveDeparturesRequest.fromJson(json);
    final name = req.source == LiveDeparturesSource.bart
        ? j.nullableString(json['stationName'])
        : req.stopName;
    return LiveTransitDeparturesBoard(request: req, displayName: name);
  }
  final LiveDeparturesRequest request;
  final String? displayName;
  final LiveDeparturesClient? client;
  @override
  State<LiveTransitDeparturesBoard> createState() =>
      _LiveTransitDeparturesBoardState();
}

class LiveBartDeparturesBoard extends StatelessWidget {
  const LiveBartDeparturesBoard({
    required this.stationAbbr,
    this.stationName,
    this.client,
    super.key,
  });
  factory LiveBartDeparturesBoard.fromJson(Map<String, Object?> m) =>
      LiveBartDeparturesBoard(
        stationAbbr: j.string(m['stationAbbr'], 'EMBR'),
        stationName: j.nullableString(m['stationName']),
      );
  final String stationAbbr;
  final String? stationName;
  final BartDeparturesClient? client;
  @override
  Widget build(BuildContext context) => LiveTransitDeparturesBoard(
    request: LiveDeparturesRequest.bart(stationAbbr: stationAbbr),
    displayName: stationName,
    client: client,
  );
}

class _LiveTransitDeparturesBoardState extends State<LiveTransitDeparturesBoard>
    with WidgetsBindingObserver {
  LiveDeparturesClient? _scope;
  LiveDeparturesClient? _client;
  var _owns = false;
  var _loading = true;
  var _gen = 0;
  Timer? _timer;
  LiveDepartureBoard? _board;
  Object? _error;
  DateTime? _at;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = LiveDeparturesScope.maybeOf(context);
    if (_resolveClient()) {
      unawaited(_load());
      _startPolling();
    }
  }

  @override
  void didUpdateWidget(covariant LiveTransitDeparturesBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final clientChanged = oldWidget.client != widget.client && _resolveClient();
    final reqChanged = oldWidget.request.cacheKey != widget.request.cacheKey;
    if (reqChanged) _board = _error = _at = null;
    if (reqChanged || clientChanged) unawaited(_load());
  }

  bool _resolveClient() {
    final ext = widget.client ?? _scope;
    if (ext != null && identical(_client, ext)) return false;
    if (ext == null && _client != null && _owns) return false;
    if (_owns) _client?.close();
    _client = ext ?? LiveDeparturesClient();
    _owns = ext == null;
    return true;
  }

  void _startPolling() => _timer ??= Timer.periodic(
    const Duration(seconds: 30),
    (_) => unawaited(_load(notify: true)),
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_client != null && _timer == null) {
        unawaited(_load(notify: true));
        _startPolling();
      }
    } else if (state != AppLifecycleState.inactive) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _gen++;
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_owns) _client?.close();
    super.dispose();
  }

  Future<void> _load({bool notify = false}) async {
    final gen = ++_gen;
    _loading = _board == null;
    if (_board == null) _error = null;
    if (notify) setState(() {});
    try {
      final b = await _client!.fetch(widget.request);
      if (!mounted || gen != _gen) return;
      _board = b;
      _error = null;
      _at = b.fetchedAt ?? DateTime.now();
    } on Object catch (e) {
      if (!mounted || gen != _gen) return;
      _error = e;
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    final req = widget.request;
    if (_loading && board == null) {
      const muted = BayHopColors.muted;
      final body = BayHopText.body(weight: FontWeight.w600, color: muted);
      final msg = 'Reaching ${_sourceLabel(req)} real-time feed...';
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: bayHopCardDecoration(),
        child: Row(
          children: [
            const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(msg, style: body)),
          ],
        ),
      );
    }
    final display = board ?? _bartFallback(req, widget.displayName);
    if (display == null) {
      return TransitNoteCard(
        tone: TransitNoteTone.warning,
        text:
            'Could not reach ${_sourceLabel(req)} live departures '
            'for ${widget.displayName ?? 'this stop'}: $_error',
      );
    }
    final (suffix, chip, color) = board == null
        ? ('offline estimates', 'Estimated', BayHopColors.warn)
        : _error != null
        ? ('cached departures', 'Cached', BayHopColors.warn)
        : board.live
        ? ('real-time', null, BayHopColors.live)
        : (
            'planned service',
            board.statusLabel ?? 'Planned',
            BayHopColors.faint,
          );
    final at = _at;
    final retry = _error != null ? ' - retrying' : '';
    final ts = at == null
        ? ''
        : ' - updated ${formatClockMinutes(at.hour * 60 + at.minute)}';
    final label = Text(
      '${display.sourceLabel} $suffix$ts$retry',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: BayHopText.body(
        size: 12,
        weight: FontWeight.w700,
        color: color,
        letterSpacing: 0.2,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Row(
            children: [
              TransitStatusDot(color: color),
              const SizedBox(width: 8),
              Expanded(child: label),
            ],
          ),
        ),
        TransitDeparturesCard.fromBartBoard(display, statusLabel: chip),
      ],
    );
  }
}

const String? Function(Object?) _s = j.nullableTrimmedString;
String _sourceLabel(LiveDeparturesRequest r) => switch (r.source) {
  LiveDeparturesSource.bart => 'BART',
  LiveDeparturesSource.sf511 => _s(r.agencyName) ?? _s(r.agency) ?? '511',
  LiveDeparturesSource.global => _s(r.stopName) ?? 'Transitland',
};

LiveDepartureBoard? _bartFallback(LiveDeparturesRequest req, String? name) {
  if (req.source != LiveDeparturesSource.bart) return null;
  final raw = req.stationAbbr ?? '';
  final st = resolveBartStation(raw) ?? bartStationForAbbr(raw);
  final clean = raw.toUpperCase().replaceAll(RegExp('[^A-Z0-9]'), '');
  final abbr = st?.abbr ?? (clean.length == 4 ? clean : '');
  final rows = _bartFallbackTable.trim().replaceAll(';\n', ';').split('\n');
  final match = rows.firstWhere(
    (r) => abbr.isNotEmpty && r.split('|')[0].split(',').contains(abbr),
    orElse: () => rows.last,
  );
  final deps = [
    for (final item in match.split('|')[1].split(';'))
      if (item.split(':') case [final l, final d, final m])
        LiveDeparture(line: 'bart-$l', destination: d, minutes: int.parse(m)),
  ];
  final label = _s(name) ?? st?.name ?? (abbr.isEmpty ? 'BART station' : abbr);
  return LiveDepartureBoard(station: label, live: false, departures: deps);
}

const _bartFallbackTable = '''
OAKL|beige:Coliseum:3;beige:Coliseum:9;beige:Coliseum:15
COLS|beige:Oakland Airport:9;orange:Richmond:6;green:Berryessa/North San Jose:11
EMBR,MONT,POWL,CIVC,16TH,24TH,GLEN,BALB,DALY|yellow:SFO / Millbrae:4;
red:Richmond:7;blue:Dublin/Pleasanton:10;green:Berryessa/North San Jose:13
RICH,DELN,PLZA,NBRK,DBRK,ASHB,MCAR,19TH,12TH,WOAK|red:SFO / Millbrae:5;
orange:Berryessa/North San Jose:8;yellow:Antioch:12
COLM,SSAN,SBRN,SFIA,MLBR|yellow:Antioch:6;red:Richmond:14
*|yellow:SFO / Millbrae:5;orange:Richmond:9;blue:Dublin/Pleasanton:14
''';
