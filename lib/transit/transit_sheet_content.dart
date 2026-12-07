import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_widgets.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/shell/generation_progress.dart';
import 'package:bayhop/shell/genui_error_card.dart';
import 'package:bayhop/shell/genui_plain_answer_card.dart';
import 'package:bayhop/transit/bayhop_atoms.dart';
import 'package:bayhop/transit/bayhop_tokens.dart';
import 'package:bayhop/transit/journey_watch_controller.dart';
import 'package:bayhop/transit/transit_mode_controller.dart';
import 'package:bayhop/transit/transit_route_request.dart';
import 'package:bayhop/transit/transit_widgets.dart';
import 'package:bayhop/util/json.dart' as ju;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:genui/genui.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

typedef _C = BayHopColors;
typedef _T = BayHopText;
typedef _Act = TransitIdleAction;

class TransitSheetContent extends StatelessWidget {
  const TransitSheetContent({
    required this.controller,
    required this.locationController,
    required this.onSuggestion,
    required this.onRouteSavedItinerary,
    this.onOpenExplore,
    this.onViewItinerary,
    this.cityListenable,
    super.key,
  });
  final TransitModeController controller;
  final UserLocationController locationController;
  final ValueChanged<String> onSuggestion;
  final VoidCallback onRouteSavedItinerary;
  final ValueChanged<String>? onOpenExplore;
  final ValueListenable<SelectedCity?>? cityListenable;
  final VoidCallback? onViewItinerary;
  @override
  Widget build(BuildContext context) {
    final c = controller;
    final s = BayHopResponsive.sidePaddingFor(context);
    final b = BayHopResponsive.resultAreaBottomPaddingFor(context);
    final near = TransitNearbyRow(
      locationController: locationController,
      onSuggestion: onSuggestion,
    );
    final ru = c.routePreviewUnavailable;
    final l = Listenable.merge([c.state, c.isPlanning, c.journeyWatch, ru]);
    final body = ListenableBuilder(
      listenable: l,
      builder: (_, _) {
        final p = ru.value ? _previewBanner() : null;
        final k = [near, ?_watchBanner(), ?p, _resultArea(c.state.value)];
        return exPadE(.fromLTRB(s, 6, s, b), exColS(k, 12));
      },
    );
    return JourneyWatchScope(controller: c.journeyWatch, child: body);
  }

  Widget _previewBanner() {
    const ic = Icon(
      PhosphorIconsRegular.mapTrifold,
      size: 16,
      color: _C.muted,
    );
    const m = 'Route preview unavailable for this trip';
    final r = exRowC([ic, exE(Text(m, style: _T.muted))], 8);
    return Container(
      padding: exHv(12, 9),
      decoration: bayHopSquircleDecoration(
        color: _C.surfaceSubtle,
        radius: 12,
        borderColor: _C.hairline,
      ),
      child: r,
    );
  }

  Widget? _watchBanner() {
    final w = controller.journeyWatch;
    final (ws, t) = (w.state, w.state.target);
    final alert = ws.status == .delayed || ws.status == .missing;
    if (t == null || !alert) return null;
    final pre = 'Your ${t.originalDepart} ${t.lineLabel} from ${t.stationName}';
    final d = (ws.driftMinutes ?? 0).abs();
    final est = ws.currentEstimateMinutes ?? 0;
    final msg = ws.status == .delayed
        ? '$pre now leaves in ~$est min (+$d min)'
        : '$pre no longer appears on the live board';
    final ic = exIc(PhosphorIconsBold.bellRinging, 17, _C.accent);
    final txt = exE(Text(msg, style: _T.body(size: 13, height: 1.35)));
    final dis = TextButton(onPressed: w.dismiss, child: const Text('Dismiss'));
    final rep = TextButton(onPressed: w.replan, child: const Text('Replan'));
    final row = exRow([ic, txt], 9);
    final btns = Row(mainAxisAlignment: .end, children: [dis, rep]);
    const p = EdgeInsets.fromLTRB(13, 11, 8, 6);
    return Container(
      padding: p,
      decoration: bayHopSquircleDecoration(
        color: _C.warnSurface,
        radius: 14,
        borderColor: const Color(0xFFE7D3AA),
      ),
      child: exColS([row, btns]),
    );
  }

  Widget _resultArea(GenUiSessionState st) {
    final (c, s) = (controller, controller.session);
    final lr = s.liveResponse;
    final del = TransitActionDelegate(
      onOpenExplore: onOpenExplore,
      onSuggestion: onSuggestion,
      itineraryController: c.itineraryController,
      onViewItinerary: onViewItinerary,
    );
    final id = st.surfaces.lastOrNull;
    final surf = id == null
        ? null
        : TransitRouteSelectionScope(
            onRouteSelected: c.handleRouteSelected,
            onRouteCleared: c.clearRouteOverlay,
            child: Surface(
              surfaceContext: s.contextFor(id),
              actionDelegate: del,
            ),
          );
    if (st.isWaiting || c.isPlanning.value) {
      if (st.isWaiting && st.isStreamingSurface && surf != null) {
        return exColS([
          surf,
          StreamingSurfaceBanner(
            liveResponse: lr,
            statusMessage: st.statusMessage,
          ),
        ], 10);
      }
      return TransitGeneratingResult(
        liveResponse: lr,
        statusMessage: st.statusMessage,
      );
    }
    final (lt, r) = (st.latestText, s.retryLast);
    if (st.error case final e?) {
      final card = GenUiErrorCard(error: e, latestText: lt, onRetry: r);
      return exColS([card, ?surf], 14);
    }
    if (lt.trim().isNotEmpty) {
      return GenUiPlainAnswerCard(text: lt, onShowAsCards: r);
    }
    if (surf != null) {
      final dg = GenUiDegradedBanner(onRegenerate: r);
      return st.isDegraded ? exColS([dg, surf], 14) : surf;
    }
    void pick(_Act a) => a.actionKey == 'route_saved_itinerary'
        ? onRouteSavedItinerary()
        : onSuggestion(a.query);
    return TransitIdleContentBuilder(
      locationController: locationController,
      itineraryController: c.itineraryController,
      cityListenable: cityListenable,
      builder: (_, ic) => TransitIdleResult(content: ic, onAction: pick),
    );
  }
}

class TransitActionDelegate implements ActionDelegate {
  const TransitActionDelegate({
    required this.onOpenExplore,
    required this.onSuggestion,
    required this.itineraryController,
    this.onViewItinerary,
  });
  final ValueChanged<String>? onOpenExplore;
  final ValueChanged<String> onSuggestion;
  final ItineraryController? itineraryController;
  final VoidCallback? onViewItinerary;
  @override
  bool handleEvent(
    BuildContext context,
    UiEvent event,
    SurfaceContext genUiContext,
    Widget Function(SurfaceDefinition, Catalog, String, DataContext)
    buildWidget,
  ) {
    if (event is! UserActionEvent) return false;
    String? s(String k) => ju.nullableTrimmedString(event.context[k]);
    switch (event.name) {
      case 'open_explore' || 'follow_up' || 'build_custom_plan':
        final q = s('query');
        if (q == null) return false;
        event.name == 'open_explore' ? onOpenExplore?.call(q) : onSuggestion(q);
        return true;
      case 'explore_place':
        final t = s('displayName') ?? s('title');
        if (t == null) return false;
        onOpenExplore?.call('Explore around $t');
        return true;
      case 'add_itinerary_stop':
        final itin = itineraryController;
        if (itin == null) return false;
        final p = event.context['place'];
        final ok = itin.addFromAction(p is Map ? ju.map(p) : event.context);
        final v = onViewItinerary;
        final bar = SnackBar(
          content: Text(ok ? 'Added to itinerary' : 'Already in itinerary'),
          action: ok && v != null
              ? SnackBarAction(label: 'View', onPressed: v)
              : null,
        );
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(bar);
        return true;
    }
    return false;
  }
}

(String, String) _nearbyCopy(LocationSnapshot s) {
  final n = s.nearestStop;
  if (s.hasLocation && n != null) {
    return (n.stop.name, '${n.stop.modeLabel} · ${n.distanceLabel} away');
  }
  const loc = 'Use current location';
  const off = 'Turn on services or search by station';
  const perm = 'Search by station or update permissions';
  const pT = 'Location permission needed';
  const uT = 'Location unavailable';
  return switch (s.status) {
    .locating => ('Finding nearby stops', 'Checking nearby transit stops'),
    .serviceDisabled => ('Location services off', off),
    .permissionDenied || .permissionDeniedForever => (pT, perm),
    .unavailable => (uT, s.message ?? 'Search by station instead'),
    .available when s.hasLocation => (loc, 'Departures near your location'),
    _ => (loc, 'Find the closest transit stop'),
  };
}

class TransitNearbyRow extends StatelessWidget {
  const TransitNearbyRow({
    required this.locationController,
    required this.onSuggestion,
    super.key,
  });
  final UserLocationController locationController;
  final ValueChanged<String> onSuggestion;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: locationController,
    builder: (_, snap, _) {
      final (title, s) = _nearbyCopy(snap);
      final near = snap.nearestStop;
      const spin = CircularProgressIndicator(strokeWidth: 2);
      final lead = snap.hasLocation
          ? const BayHopLiveDot(size: 8.5)
          : exIc(PhosphorIconsRegular.crosshair, 17, _C.teal);
      final trail = snap.status == .locating
          ? const SizedBox.square(dimension: 17, child: spin)
          : exIc(PhosphorIconsRegular.caretRight, 16, _C.faint);
      final s1 = TextSpan(text: title, style: _T.bold.copyWith(fontSize: 13.5));
      final s2 = TextSpan(
        text: ' · $s',
        style: _T.muted.copyWith(fontSize: 13),
      );
      final sp = TextSpan(children: [s1, s2]);
      final txt = Text.rich(sp, maxLines: 1, overflow: .ellipsis);
      final q = near != null ? 'Next departures from ${near.stop.name}' : _qDep;
      void tap() => snap.hasLocation
          ? onSuggestion(q)
          : unawaited(locationController.refresh());
      final body = exPadE(exHv(13, 11), exRowC([lead, exE(txt), trail], 10));
      return Container(
        decoration: bayHopSquircleDecoration(
          color: _C.surface,
          radius: 14,
          borderColor: _C.hairline,
        ),
        child: exTap(body, tap, 14),
      );
    },
  );
}

class TransitIdleContentBuilder extends StatelessWidget {
  const TransitIdleContentBuilder({
    required this.locationController,
    required this.itineraryController,
    required this.builder,
    this.cityListenable,
    super.key,
  });
  final UserLocationController locationController;
  final ItineraryController? itineraryController;
  final ValueListenable<SelectedCity?>? cityListenable;
  final Widget Function(BuildContext, TransitIdleContent) builder;
  @override
  Widget build(BuildContext context) {
    final lc = locationController;
    final ic = itineraryController;
    final cl = cityListenable;
    final l = Listenable.merge([lc, ?ic, ?cl]);
    Widget b(BuildContext ctx, Widget? _) {
      final a = _buildIdleActions(lc.value, ic?.value ?? const [], cl?.value);
      return builder(ctx, TransitIdleContent(actions: a));
    }

    return ListenableBuilder(listenable: l, builder: b);
  }
}

const _qDep =
    'Next departures from the closest transit stop to my current location';
const _qReach =
    'Show the best places I can reach by transit in about 30 minutes '
    'from my current location, with route options';
const _qStat =
    'Are there any transit delays or disruptions near my current '
    'location right now?';

const List<(IconData, Color)> _themes = [
  (PhosphorIconsRegular.clockCountdown, _C.ink),
  (PhosphorIconsRegular.path, _C.ink),
  (PhosphorIconsRegular.warningCircle, _C.warnText),
  (PhosphorIconsFill.bookmarkSimple, _C.accent),
];

_Act _a(int i, String k, String t, String s, [String? q]) => _Act(
  actionKey: k,
  title: t,
  subtitle: s,
  query: q ?? t,
  icon: _themes[i].$1,
  tint: _C.surfaceSubtle,
  iconColor: _themes[i].$2,
);

List<_Act> _buildIdleActions(
  LocationSnapshot loc,
  List<ItineraryStop> stops,
  SelectedCity? city,
) {
  const sRt = 'Downtown Berkeley → SFO';
  const sRtQ = 'Downtown Berkeley to SFO, leave now';
  final rt = _a(1, 'starter_route', sRt, 'Trip · fastest 58 min', sRtQ);
  const sSt = 'Is the Yellow Line delayed?';
  final st = _a(2, 'starter_status', sSt, 'Service status');
  final n = stops.length;
  final itQ = n == 0 ? null : transitRouteRequestFor(stops);
  final sIt = 'Trip · $n saved ${n == 1 ? 'stop' : 'stops'}';
  final (kIt, rIt) = ('route_saved_itinerary', 'Route saved itinerary');
  final itin = itQ == null ? null : _a(3, kIt, rIt, sIt, itQ);
  final near = loc.hasLocation ? loc.nearestStop : null;
  if (near != null) {
    final t = 'Next departures from ${near.stop.name}';
    final s = '${near.stop.modeLabel} · ${near.distanceLabel} away';
    return [?itin, _a(0, 'nearby_departures', t, s), if (itin == null) rt, st];
  }
  if (loc.hasLocation) {
    final (fix, c) = (loc.fix, city);
    final r = fix == null || c == null || c.isApproximate ? '' : c.name.trim();
    final d = c == null || fix == null
        ? 1e9
        : fix.coordinate.distanceTo(
            .new(latitude: c.latitude, longitude: c.longitude),
          );
    String w(String b) => r.isNotEmpty && d <= 60000 ? '$b · $r' : b;
    const gD = 'Departures near me';
    const gR = 'Where can I go in 30 minutes?';
    const gS = 'Any disruptions nearby?';
    final dep = _a(0, 'global_departures', gD, w('Live departures'), _qDep);
    final rch = _a(1, 'global_reach', gR, w('Trip ideas'), _qReach);
    final dis = _a(2, 'global_status', gS, w('Service status'), _qStat);
    return [?itin, dep, if (itin == null) rch, dis];
  }
  const sDep = 'Next trains from Embarcadero';
  return [itin ?? rt, _a(0, 'starter_departures', sDep, 'Live departures'), st];
}

class TransitIdleContent {
  const TransitIdleContent({required this.actions});
  final List<TransitIdleAction> actions;
}

class TransitIdleAction {
  const TransitIdleAction({
    required this.actionKey,
    required this.title,
    required this.subtitle,
    required this.query,
    required this.icon,
    required this.tint,
    required this.iconColor,
  });
  final String actionKey;
  final String title;
  final String subtitle;
  final String query;
  final IconData icon;
  final Color tint;
  final Color iconColor;
}

class TransitIdleResult extends StatelessWidget {
  const TransitIdleResult({
    required this.content,
    required this.onAction,
    super.key,
  });
  final TransitIdleContent content;
  final ValueChanged<TransitIdleAction> onAction;
  @override
  Widget build(BuildContext context) => exCol([
    Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Text('QUICK ROUTES', style: _T.label),
    ),
    bayHopGroupedList(
      children: [
        for (final a in content.actions)
          TransitIdleActionTile(
            key: ValueKey('idle-action-${a.actionKey}'),
            action: a,
            onTap: () => onAction(a),
          ),
      ],
    ),
  ], 8);
}

class TransitGeneratingResult extends StatelessWidget {
  const TransitGeneratingResult({
    required this.liveResponse,
    this.statusMessage,
    super.key,
  });
  final ValueListenable<String> liveResponse;
  final String? statusMessage;
  @override
  Widget build(BuildContext context) {
    Widget bar(double f, double h, [double r = 7]) => FractionallySizedBox(
      alignment: .centerLeft,
      widthFactor: f,
      child: BayHopSkeletonBar(width: .infinity, height: h, radius: r),
    );
    final b = [bar(0.32, 12), bar(0.55, 38, 10), bar(1, 9, 5), bar(0.76, 9, 5)];
    final card = bayHopCard(child: exCol(b, 12));
    return GenerationProgress(
      liveResponse: liveResponse,
      statusMessage: statusMessage,
      child: card,
    );
  }
}

class TransitIdleActionTile extends StatelessWidget {
  const TransitIdleActionTile({
    required this.action,
    required this.onTap,
    super.key,
  });
  final TransitIdleAction action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final ic = exIc(action.icon, 19, action.iconColor);
    final ttl = exTxt(action.title, exSt(14.5, _C.ink, .w600));
    final mid = exCol([ttl, exTxt(action.subtitle, _T.muted)], 1);
    final chev = exIc(PhosphorIconsRegular.caretRight, 15, _C.faint);
    return exTap(
      exPadE(exHv(14, 12), exRowC([ic, exE(mid), chev], 12)),
      onTap,
      12,
    );
  }
}
