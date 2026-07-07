import 'dart:async';

import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:bayhop/transit/live_departures_scope.dart';
import 'package:bayhop/transit/transit_lines.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:bayhop/util/json.dart' as json_value;
import 'package:flutter/material.dart';

class LiveTransitDeparturesBoard extends StatefulWidget {
  const LiveTransitDeparturesBoard({
    required this.request,
    this.displayName,
    this.client,
    super.key,
  });

  factory LiveTransitDeparturesBoard.fromJson(Map<String, Object?> json) {
    final source = json_value.string(json['source']).toLowerCase();
    final stationAbbr = json_value.nullableString(json['stationAbbr']);
    final agency = json_value.nullableString(json['agency']);
    final stopCode = json_value.nullableString(json['stopCode']);
    final stopName = json_value.nullableString(json['stopName']);
    final lat = json_value.nullableDouble(json['lat']);
    final lng = json_value.nullableDouble(json['lng']);

    final isGlobal =
        source == 'global' ||
        (source.isEmpty &&
            stationAbbr == null &&
            agency == null &&
            stopCode == null &&
            ((lat != null && lng != null) || stopName != null));
    if (isGlobal) {
      return LiveTransitDeparturesBoard(
        request: LiveDeparturesRequest.global(
          stopName: stopName,
          lat: lat,
          lng: lng,
          radiusMeters: json_value.nullableDouble(json['radiusMeters']),
          lineFilter: json_value.nullableString(json['lineFilter']),
        ),
        displayName: stopName,
      );
    }

    if (source != '511' && stationAbbr != null) {
      return LiveTransitDeparturesBoard(
        request: LiveDeparturesRequest.bart(stationAbbr: stationAbbr),
        displayName: json_value.nullableString(json['stationName']),
      );
    }

    if (source == '511' || agency != null) {
      return LiveTransitDeparturesBoard(
        request: LiveDeparturesRequest.sf511(
          agency: agency,
          agencyName: json_value.nullableString(json['agencyName']),
          stopCode: stopCode,
          stopName: stopName,
          lineFilter: json_value.nullableString(json['lineFilter']),
        ),
        displayName: stopName,
      );
    }

    // Legacy payloads with no identifying fields at all keep the historic
    // Embarcadero default.
    return LiveTransitDeparturesBoard(
      request: LiveDeparturesRequest.bart(
        stationAbbr: json_value.string(json['stationAbbr'], 'EMBR'),
      ),
      displayName: json_value.nullableString(json['stationName']),
    );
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

  factory LiveBartDeparturesBoard.fromJson(Map<String, Object?> json) {
    return LiveBartDeparturesBoard(
      stationAbbr: json_value.string(json['stationAbbr'], 'EMBR'),
      stationName: json_value.nullableString(json['stationName']),
    );
  }

  final String stationAbbr;
  final String? stationName;
  final BartDeparturesClient? client;

  @override
  Widget build(BuildContext context) {
    return LiveTransitDeparturesBoard(
      request: LiveDeparturesRequest.bart(stationAbbr: stationAbbr),
      displayName: stationName,
      client: client,
    );
  }
}

class _LiveTransitDeparturesBoardState extends State<LiveTransitDeparturesBoard>
    with WidgetsBindingObserver {
  LiveDeparturesClient? _resolvedClient;
  bool _ownsClient = false;
  Timer? _refreshTimer;
  LiveDepartureBoard? _board;
  Object? _error;
  DateTime? _updatedAt;
  bool _loading = true;

  LiveDeparturesClient get _client => _resolvedClient!;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Resolution precedence: widget-injected (tests) → app scope (shared
    // caches survive board unmounts) → self-created (standalone pumps).
    // Inherited lookups are not legal in initState, so the initial load and
    // the poll timer start here, on the first run only.
    if (_resolvedClient == null) {
      final injected = widget.client ?? LiveDeparturesScope.maybeOf(context);
      _resolvedClient = injected ?? LiveDeparturesClient();
      _ownsClient = injected == null;
      unawaited(_load());
      _startPolling();
    }
  }

  void _startPolling() {
    if (_refreshTimer != null) return;
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_load()),
    );
  }

  void _stopPolling() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Polling live departures while the app is backgrounded wastes API
    // quota and battery.
    switch (state) {
      case AppLifecycleState.resumed:
        if (_resolvedClient != null && _refreshTimer == null) {
          unawaited(_load());
          _startPolling();
        }
      case AppLifecycleState.inactive:
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        _stopPolling();
    }
  }

  @override
  void didUpdateWidget(covariant LiveTransitDeparturesBoard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request.cacheKey != widget.request.cacheKey) {
      _board = null;
      _error = null;
      _updatedAt = null;
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPolling();
    if (_ownsClient) _resolvedClient?.close();
    super.dispose();
  }

  Future<void> _load() async {
    final request = widget.request;
    setState(() {
      _loading = _board == null;
      _error = null;
    });

    try {
      final board = await _client.fetch(request);
      if (!mounted || widget.request.cacheKey != request.cacheKey) return;
      setState(() {
        _board = board;
        _error = null;
        _updatedAt = DateTime.now();
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted || widget.request.cacheKey != request.cacheKey) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final board = _board;
    if (_loading && board == null) {
      return _LoadingCard(
        message:
            'Reaching ${_sourceLabelFor(widget.request)} real-time feed...',
      );
    }

    final status = _liveDepartureStatusFor(board);
    final displayBoard =
        board ??
        _fallbackBoardFor(
          widget.request,
          widget.displayName,
        );
    if (displayBoard == null) {
      return TransitNoteCard(
        tone: TransitNoteTone.warning,
        text:
            'Could not reach ${_sourceLabelFor(widget.request)} live '
            'departures for ${widget.displayName ?? 'this stop'}: $_error',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: _LiveHeader(
            updatedAt: _updatedAt,
            retrying: _error != null,
            status: status,
            sourceLabel: displayBoard.sourceLabel,
          ),
        ),
        TransitDeparturesCard.fromBartBoard(
          displayBoard,
          statusLabel: status.departuresLabel,
        ),
      ],
    );
  }

  _LiveDepartureStatus _liveDepartureStatusFor(LiveDepartureBoard? board) {
    if (board == null) return _LiveDepartureStatus.offlineEstimate;
    if (_error != null) return _LiveDepartureStatus.cached;
    if (!board.live) return _LiveDepartureStatus.planned;
    return _LiveDepartureStatus.live;
  }
}

enum _LiveDepartureStatus { live, planned, cached, offlineEstimate }

extension on _LiveDepartureStatus {
  String headerLabel(String sourceLabel) {
    return switch (this) {
      _LiveDepartureStatus.live => '$sourceLabel real-time',
      _LiveDepartureStatus.planned => '$sourceLabel planned service',
      _LiveDepartureStatus.cached => '$sourceLabel cached departures',
      _LiveDepartureStatus.offlineEstimate => '$sourceLabel offline estimates',
    };
  }

  String? get departuresLabel {
    return switch (this) {
      _LiveDepartureStatus.live => null,
      _LiveDepartureStatus.planned => 'Planned',
      _LiveDepartureStatus.cached => 'Cached',
      _LiveDepartureStatus.offlineEstimate => 'Estimated',
    };
  }

  Color get color {
    return switch (this) {
      _LiveDepartureStatus.live => BayHopColors.live,
      _LiveDepartureStatus.planned => BayHopColors.faint,
      _LiveDepartureStatus.cached => BayHopColors.warn,
      _LiveDepartureStatus.offlineEstimate => BayHopColors.warn,
    };
  }
}

class _LiveHeader extends StatelessWidget {
  const _LiveHeader({
    required this.updatedAt,
    required this.retrying,
    required this.status,
    required this.sourceLabel,
  });

  final DateTime? updatedAt;
  final bool retrying;
  final _LiveDepartureStatus status;
  final String sourceLabel;

  @override
  Widget build(BuildContext context) {
    final suffix = updatedAt == null
        ? ''
        : ' - updated '
              '${formatClockMinutes(updatedAt!.hour * 60 + updatedAt!.minute)}';
    return Row(
      children: [
        TransitStatusDot(color: status.color),
        const SizedBox(width: 8),
        Text(
          '${status.headerLabel(sourceLabel)}$suffix'
          '${retrying ? ' - retrying' : ''}',
          style: BayHopText.body(
            size: 12,
            weight: FontWeight.w700,
            color: status.color,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: bayHopCardDecoration(),
      child: Row(
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: BayHopText.body(
                weight: FontWeight.w600,
                color: BayHopColors.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

LiveDepartureBoard _estimatedLiveDepartureBoard(
  String stationAbbr,
  String? stationName,
) {
  return LiveDepartureBoard(
    station: _estimatedBartStationName(stationAbbr, stationName),
    live: false,
    departures: _estimatedBartDeparturesFor(stationAbbr),
  );
}

LiveDepartureBoard? _fallbackBoardFor(
  LiveDeparturesRequest request,
  String? displayName,
) {
  if (request.source != LiveDeparturesSource.bart) return null;
  return _estimatedLiveDepartureBoard(request.stationAbbr ?? '', displayName);
}

String _sourceLabelFor(LiveDeparturesRequest request) {
  return switch (request.source) {
    LiveDeparturesSource.bart => 'BART',
    LiveDeparturesSource.sf511 => _stringFromParts([
      request.agencyName,
      request.agency,
      '511',
    ]),
    LiveDeparturesSource.global => _stringFromParts([
      request.stopName,
      'Transitland',
    ]),
  };
}

String _stringFromParts(List<String?> parts) {
  for (final part in parts) {
    final text = part?.trim();
    if (text != null && text.isNotEmpty) return text;
  }
  return '';
}

String _estimatedBartStationName(String stationAbbr, String? stationName) {
  if (stationName != null && stationName.isNotEmpty) return stationName;

  final station = _bartStationForLiveInput(stationAbbr);
  if (station != null) return station.name;

  final normalizedStation = _normalizeBartStationAbbr(stationAbbr);
  return normalizedStation.isEmpty ? 'BART station' : normalizedStation;
}

List<LiveDeparture> _estimatedBartDeparturesFor(String stationAbbr) {
  final normalizedStation = _normalizeBartStationAbbr(stationAbbr);
  if (normalizedStation == 'OAKL') return _oakConnectorDepartures;
  if (normalizedStation == 'COLS') return _coliseumDepartures;
  if (_sfCoreStations.contains(normalizedStation)) return _sfCoreDepartures;
  if (_eastBayNorthStations.contains(normalizedStation)) {
    return _eastBayNorthDepartures;
  }
  if (_peninsulaStations.contains(normalizedStation)) {
    return _peninsulaDepartures;
  }

  return _defaultBartDepartures;
}

String _normalizeBartStationAbbr(String stationAbbr) {
  final station = _bartStationForLiveInput(stationAbbr);
  if (station != null) return station.abbr;

  final cleaned = stationAbbr.toUpperCase().replaceAll(
    RegExp('[^A-Z0-9]'),
    '',
  );
  return cleaned.length == 4 ? cleaned : '';
}

BartStation? _bartStationForLiveInput(String input) {
  return resolveBartStation(input) ?? bartStationForAbbr(input);
}

const _sfCoreStations = {
  'EMBR',
  'MONT',
  'POWL',
  'CIVC',
  '16TH',
  '24TH',
  'GLEN',
  'BALB',
  'DALY',
};

const _eastBayNorthStations = {
  'RICH',
  'DELN',
  'PLZA',
  'NBRK',
  'DBRK',
  'ASHB',
  'MCAR',
  '19TH',
  '12TH',
  'WOAK',
};

const _peninsulaStations = {
  'COLM',
  'SSAN',
  'SBRN',
  'SFIA',
  'MLBR',
};

const _sfCoreDepartures = [
  LiveDeparture(
    line: 'bart-yellow',
    destination: 'SFO / Millbrae',
    minutes: 4,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-red',
    destination: 'Richmond',
    minutes: 7,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-blue',
    destination: 'Dublin/Pleasanton',
    minutes: 10,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-green',
    destination: 'Berryessa/North San Jose',
    minutes: 13,
    live: false,
  ),
];

const _eastBayNorthDepartures = [
  LiveDeparture(
    line: 'bart-red',
    destination: 'SFO / Millbrae',
    minutes: 5,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-orange',
    destination: 'Berryessa/North San Jose',
    minutes: 8,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-yellow',
    destination: 'Antioch',
    minutes: 12,
    live: false,
  ),
];

const _peninsulaDepartures = [
  LiveDeparture(
    line: 'bart-yellow',
    destination: 'Antioch',
    minutes: 6,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-red',
    destination: 'Richmond',
    minutes: 14,
    live: false,
  ),
];

const _coliseumDepartures = [
  LiveDeparture(
    line: oakAirportConnectorLineId,
    destination: 'Oakland Airport',
    minutes: oakAirportConnectorMinutes,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-orange',
    destination: 'Richmond',
    minutes: 6,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-green',
    destination: 'Berryessa/North San Jose',
    minutes: 11,
    live: false,
  ),
];

const _oakConnectorDepartures = [
  LiveDeparture(
    line: oakAirportConnectorLineId,
    destination: 'Coliseum',
    minutes: 3,
    live: false,
  ),
  LiveDeparture(
    line: oakAirportConnectorLineId,
    destination: 'Coliseum',
    minutes: oakAirportConnectorMinutes,
    live: false,
  ),
  LiveDeparture(
    line: oakAirportConnectorLineId,
    destination: 'Coliseum',
    minutes: 15,
    live: false,
  ),
];

const _defaultBartDepartures = [
  LiveDeparture(
    line: 'bart-yellow',
    destination: 'SFO / Millbrae',
    minutes: 5,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-orange',
    destination: 'Richmond',
    minutes: 9,
    live: false,
  ),
  LiveDeparture(
    line: 'bart-blue',
    destination: 'Dublin/Pleasanton',
    minutes: 14,
    live: false,
  ),
];
