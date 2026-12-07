import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/directions/google_directions_client.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/genui_tools.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/places/places.dart';
import 'package:bayhop/transit/google_routes_transit_client.dart';
import 'package:bayhop/transit/live_departures_client.dart';
import 'package:flutter/foundation.dart';
import 'package:genui/genui.dart';

class ExploreModeController extends ChangeNotifier {
  ExploreModeController({
    required this._location,
    required this.itineraryController,
    this.placeOverlayController,
    this.exploreContext,
    GooglePlacesClient? placesClient,
    TransitRouteClient? routeClient,
    DirectionsClient? directionsClient,
    LiveDeparturesClient? liveDeparturesClient,
    DateTime Function()? currentTime,
    ModelClient Function({required String systemPrompt})? modelClientBuilder,
    ExploreSessionStore? sessionStore,
  }) : _store = sessionStore ?? ExploreSessionStore() {
    session = .new(
      catalogBuilder: () => _catalog,
      systemPrompt: exploreSystemPrompt,
      contextProvider: _contextForModel,
      tools: buildBayHopGenUiTools(
        placesClient: placesClient,
        routeClient: routeClient,
        directionsClient: directionsClient,
        liveDeparturesClient: liveDeparturesClient,
        now: currentTime,
      ),
      currentTime: currentTime,
      modelClientBuilder: ({required systemPrompt}) =>
          _model = (modelClientBuilder ?? InceptionModelClient.new)(
            systemPrompt: systemPrompt,
          ),
    );
    session.conversationState.addListener(_syncHistory);
    if (exploreContext?.cityController case final cc?) {
      _lastCityKey = cc.value?.cityKey;
      cc.addListener(_onCityChanged);
    }
    if (_sessionCityKey() case final k?) _restore = _restoreFor(k, _gen);
  }

  static const _noLoc =
      'User location snapshot: unavailable (location has not been shared). '
      "Do not infer the user's current neighborhood.";

  final ValueListenable<LocationSnapshot> _location;
  final ItineraryController itineraryController;
  final MapPlaceOverlayController? placeOverlayController;
  final ExploreContextController? exploreContext;
  late final Catalog _catalog = buildExploreCatalog(
    routeOriginProvider: () => _location.value.fix?.coordinate,
  );
  late final GenUiSession session;
  late final ModelClient _model;
  final ExploreSessionStore _store;
  final _history = <ExploreSurfaceSnapshot>[];
  Timer? _timer;
  Future<void>? _restore;
  String _latestRequest = '';
  int _index = -1;
  int _gen = 0;
  String? _lastCityKey;
  String? _autoOverviewKey;
  bool _disposed = false;
  bool _active = false;
  bool _restoring = false;
  bool _resetting = false;
  bool _dismissedPlainText = false;

  ValueListenable<GenUiSessionState> get state => session.conversationState;
  ExploreSurfaceSnapshot? get selectedSnapshot =>
      _index < 0 ? null : _history[_index];
  bool get canGoBack => _index > 0;
  bool get showPlainText => !_dismissedPlainText;
  String get latestRequest => _latestRequest;
  bool get isActive => _active;
  String? get _cityKey => exploreContext?.cityController.value?.cityKey;
  String get _overviewKey => _cityKey ?? 'no-city';
  set isActive(bool value) {
    if (_active == value) return;
    _active = value;
    if (value) ensureOverview();
  }

  void ensureOverview() => switch (_restore) {
    final f? => unawaited(f.then(_onRestored)),
    null => _ensureOverviewNow(),
  };
  void _onRestored(void _) {
    if (!_disposed && _active) _ensureOverviewNow();
  }

  void sendMessage(String text) {
    final req = text.trim();
    if (req.isEmpty) return;
    _cancelPendingRestore();
    _dismissedPlainText = false;
    _autoOverviewKey = _overviewKey;
    if (_index >= 0) _dropForward();
    _latestRequest = req;
    _clearOverlays();
    unawaited(session.sendMessage(req));
    notifyListeners();
  }

  void goBack() {
    if (_index <= 0) return;
    _dismissedPlainText = true;
    _index--;
    _clearOverlays();
    notifyListeners();
  }

  void _cancelPendingRestore() {
    if (_restore == null && _timer == null) return;
    _gen++;
    _restore = null;
    _timer?.cancel();
    _timer = null;
  }

  void _handleSnapshotUiEvent(UiEvent e) {
    if (e is UserActionEvent) {
      _cancelPendingRestore();
      _dismissedPlainText = false;
      if (_index >= 0) _dropForward();
      final ctx = e.context;
      for (final k in const ['query', 'instruction', 'title', 'displayName']) {
        final v = ctx[k];
        if (v is String && v.trim().isNotEmpty) {
          _latestRequest = v.trim();
          break;
        }
      }
      _clearOverlays();
      notifyListeners();
    }
    session.handleUiEvent(e);
  }

  @override
  void dispose() {
    _disposed = true;
    _gen++;
    _timer?.cancel();
    session.conversationState.removeListener(_syncHistory);
    exploreContext?.cityController.removeListener(_onCityChanged);
    _dropForward(-1);
    session.dispose();
    super.dispose();
  }

  void _ensureOverviewNow() {
    if (_autoOverviewKey == _overviewKey || state.value.isWaiting) return;
    _autoOverviewKey = _overviewKey;
    if (_history.isEmpty) sendMessage(_overviewPrompt());
  }

  void _clearOverlays() => placeOverlayController
    ?..clearSearchResults()
    ..clearModelAnnotations();
  String _contextForModel() => [
    exploreContext?.toPromptContext() ??
        _location.value.promptContext ??
        _noLoc,
    itineraryController.toPromptContext(),
  ].join(' ');
  String _overviewPrompt() => switch (exploreContext?.cityController.value) {
    final c? =>
      'Generate my personalized Explore overview for ${c.displayLabel} '
          'right now, using my context.',
    null =>
      'Generate my personalized Explore overview. No city is selected yet, '
          'so include options asking me to pick a city or use my location.',
  };
  String? _sessionCityKey() {
    if (exploreContext != null) return _cityKey;
    final c = _location.value.fix?.coordinate;
    return c == null
        ? null
        : '${c.latitude.toStringAsFixed(3)},${c.longitude.toStringAsFixed(3)}';
  }

  void _onCityChanged() {
    final key = _cityKey;
    if (key == _lastCityKey) return;
    final prev = _lastCityKey;
    _lastCityKey = key;
    final gen = ++_gen;
    if ((prev, _latestRequest, state.value.isWaiting) == (null, '', false) &&
        key != null &&
        _history.isEmpty) {
      _restore = _restoreFor(key, gen, true);
      return;
    }
    _restore = null;
    _resetting = true;
    _dismissedPlainText = false;
    _latestRequest = '';
    _autoOverviewKey = null;
    _clearOverlays();
    _dropForward(-1);
    unawaited(_store.clear().catchError(_logErr('clear')));
    notifyListeners();
    unawaited(
      session.resetConversation().then((_) {
        if (_disposed || gen != _gen) return;
        _resetting = false;
        _dropForward(-1);
        notifyListeners();
        if (_active) sendMessage(_overviewPrompt());
      }),
    );
  }

  Future<StoredExploreSession?> _loadStored() {
    _timer?.cancel();
    final c = Completer<StoredExploreSession?>();
    void done(StoredExploreSession? v, [Object? e, StackTrace? st]) {
      _timer?.cancel();
      _timer = null;
      if (c.isCompleted) return;
      e != null ? c.completeError(e, st) : c.complete(v);
    }

    _timer = Timer(const .new(seconds: 2), () => done(null));
    unawaited(
      _store.load().then(
        done,
        onError: (Object e, StackTrace s) => done(null, e, s),
      ),
    );
    return c.future;
  }

  Future<void> _restoreFor(String key, int gen, [bool onMiss = false]) async {
    bool stale() => _disposed || gen != _gen || _sessionCityKey() != key;
    var restored = false;
    try {
      final s = await _loadStored();
      if (s == null || s.cityKey != key || stale()) return;
      _latestRequest = s.latestRequest;
      _restoring = true;
      restored = await session.restoreConversation(s.history);
      _restoring = false;
      if (stale()) return;
      if (restored) _autoOverviewKey = _overviewKey;
      if (!restored) _latestRequest = '';
    } on Object catch (e, st) {
      _restoring = false;
      _logErr('restore')(e, st);
    } finally {
      if (gen == _gen) {
        _restore = null;
        if (onMiss && !restored && !_disposed && _active) _ensureOverviewNow();
      }
    }
  }

  void _syncHistory() {
    if (_disposed || _resetting) return;
    final s = session.conversationState.value;
    if (s.isWaiting) return;
    if (s.error != null || s.latestText.trim().isNotEmpty) return;
    if (s.surfaces.isEmpty) return;
    final live = session.contextFor(s.surfaces.last);
    final def = live.definition.value;
    if (def == null || !def.components.containsKey('root')) return;
    final defJson = def.toJson();
    final rawData = live.dataModel.getValue<Object?>(DataPath.root);
    final dataJson = rawData == null ? '{}' : jsonEncode(rawData);
    final sig = '${jsonEncode(defJson)}|$dataJson';
    final isNew = _history.lastOrNull?.signature != sig;
    if (isNew) {
      _dropForward();
      final snapModel = InMemoryDataModel();
      if (rawData != null) {
        try {
          snapModel.update(DataPath.root, jsonDecode(dataJson));
        } on Object {
          // Leave empty if not JSON-serializable.
        }
      }
      _history.add(
        ._(_latestRequest, sig, live, .fromJson(defJson), snapModel, this),
      );
      if (_history.length > 20) _history.removeAt(0).dispose();
    }
    if (isNew || _index != _history.length - 1) {
      _index = _history.length - 1;
      notifyListeners();
    }
    final ck = !isNew || _restoring ? null : _sessionCityKey();
    if (ck != null) {
      final saved = StoredExploreSession(
        cityKey: ck,
        latestRequest: _latestRequest,
        history: .of(_model.history),
      );
      unawaited(_store.save(saved).catchError(_logErr('save')));
    }
  }

  void _dropForward([int? index]) {
    if (index != null) _index = index;
    final keep = _index + 1;
    if (keep >= _history.length) return;
    for (final s in _history.skip(keep)) {
      s.dispose();
    }
    _history.removeRange(keep, _history.length);
  }

  void Function(Object, StackTrace) _logErr(String op) => (e, st) {
    debugPrint('Failed to $op explore session: $e');
    debugPrintStack(stackTrace: st);
  };
}

class ExploreSurfaceSnapshot implements SurfaceContext {
  ExploreSurfaceSnapshot._(
    this.request,
    this.signature,
    this._live,
    SurfaceDefinition def,
    this._dataModel,
    this._owner,
  ) : _def = ValueNotifier(def);
  final String request;
  final String signature;
  final SurfaceContext _live;
  final ValueNotifier<SurfaceDefinition?> _def;
  final InMemoryDataModel _dataModel;
  final ExploreModeController _owner;
  @override
  Catalog? get catalog => _owner._catalog;
  @override
  String get surfaceId => _live.surfaceId;
  @override
  DataModel get dataModel => _dataModel;
  @override
  ValueListenable<SurfaceDefinition?> get definition => _def;
  SurfaceContext get surfaceContext => this;
  @override
  void handleUiEvent(UiEvent e) => _owner._handleSnapshotUiEvent(e);
  @override
  void reportError(Object e, StackTrace? st) => _live.reportError(e, st);
  void dispose() {
    _def.dispose();
    _dataModel.dispose();
  }
}
