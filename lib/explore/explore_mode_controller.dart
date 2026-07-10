import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_context.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/explore/itinerary.dart';
import 'package:bayhop/location/location.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/foundation.dart';
import 'package:genui/genui.dart';

/// Owns the explore mode's non-widget state: its GenUI session and the
/// browse-history snapshots that power the Back chip.
///
/// Extracted from the old explore page so the shell can keep the session (and
/// its conversation plus history) alive across mode switches while swapping
/// only the sheet content widgets. Notifies listeners when the selected
/// history entry changes.
class ExploreModeController extends ChangeNotifier {
  ExploreModeController({
    required this._locationListenable,
    required this.itineraryController,
    this.placeOverlayController,
    this.exploreContext,
    DateTime Function()? currentTime,
    ModelClient Function({required String systemPrompt})? modelClientBuilder,
    ExploreSessionStore? sessionStore,
  }) {
    _sessionStore = sessionStore ?? ExploreSessionStore();
    session = GenUiSession(
      catalogBuilder: () => _catalog,
      systemPrompt: exploreSystemPrompt,
      contextProvider: _contextForModel,
      currentTime: currentTime,
      modelClientBuilder: ({required systemPrompt}) {
        final builder = modelClientBuilder ?? InceptionModelClient.new;
        final client = builder(systemPrompt: systemPrompt);
        _modelClient = client;
        return client;
      },
    );

    // The session updates its surface registry synchronously before flipping
    // isWaiting, so reading definitions straight from the registry on state
    // changes is deterministic - no stream-event races.
    session.conversationState.addListener(_syncHistoryWithConversation);

    final cityController = exploreContext?.cityController;
    if (cityController != null) {
      _lastCityKey = _cityKeyFor(cityController.value);
      cityController.addListener(_handleCityChanged);
    }

    final initialCityKey = _sessionCityKey();
    if (initialCityKey != null) {
      _restoreFuture = _restoreSession(initialCityKey);
    } else {
      _restoreComplete = true;
    }
  }

  final ValueListenable<LocationSnapshot> _locationListenable;

  /// The shared itinerary; exposed so sheet content can build its action
  /// delegate against the same instance.
  final ItineraryController itineraryController;
  final MapPlaceOverlayController? placeOverlayController;

  /// The live explore context (city, weather, prefs); null keeps the legacy
  /// location+itinerary context.
  final ExploreContextController? exploreContext;

  late final Catalog _catalog = buildExploreCatalog(
    routeOriginProvider: () => _locationListenable.value.fix?.coordinate,
  );

  /// Defensive ceiling on how long a stored-session load may block restore.
  /// `BayHopShellPage.exploreSessionStore` lets the shell and test harness
  /// inject an instant store, so tests do not rely on this timer for liveness.
  /// A genuinely slow or stuck load still falls through to a fresh overview
  /// instead of permanently blocking Explore, matching the pre-restore
  /// behavior.
  /// Uses an explicit, cancellable [Timer] (not [Future.timeout]) so a
  /// controller disposed before the load settles never leaves a pending
  /// timer behind.
  static const _restoreLoadTimeout = Duration(seconds: 2);

  /// The explore GenUI session; lives as long as the controller.
  late final GenUiSession session;
  late final ModelClient _modelClient;
  late final ExploreSessionStore _sessionStore;
  Timer? _restoreLoadTimer;

  final _history = <ExploreSurfaceSnapshot>[];
  int _historyIndex = -1;
  String _latestRequest = '';
  bool _isDisposed = false;
  bool _isActive = false;
  String? _lastCityKey;
  String? _autoOverviewKey;
  Future<bool>? _restoreFuture;
  bool _restoreComplete = false;

  /// The session state the sheet renders from.
  ValueListenable<GenUiSessionState> get state => session.conversationState;

  /// The history entry currently shown, or null before the first result.
  ExploreSurfaceSnapshot? get selectedSnapshot =>
      _historyIndex < 0 ? null : _history[_historyIndex];

  /// Whether an earlier generated result exists to go back to.
  bool get canGoBack => _historyIndex > 0;

  /// The request text behind the latest generation (drives remix labels).
  String get latestRequest => _latestRequest;

  /// Sends an explore request, truncating any forward history first.
  void sendMessage(String text) {
    final request = text.trim();
    if (request.isEmpty) return;

    _truncateForwardHistory();
    _latestRequest = request;
    placeOverlayController?.clearSearchResults();
    placeOverlayController?.clearModelAnnotations();
    unawaited(session.sendMessage(request));
    notifyListeners();
  }

  /// Steps back to the previous generated result.
  void goBack() {
    if (_historyIndex <= 0) return;
    _historyIndex--;
    notifyListeners();
  }

  /// Whether explore is the visible mode. Activating triggers the automatic
  /// overview when the conversation is still empty.
  bool get isActive => _isActive;
  set isActive(bool value) {
    if (_isActive == value) return;
    _isActive = value;
    if (value) ensureOverview();
  }

  /// Auto-generates the personalized overview for the current city when the
  /// conversation is empty and nothing is in flight.
  ///
  /// Fires at most once per city (or once with no city) so a failed overview
  /// shows its error card instead of retrying in a loop; the user can still
  /// retry or type a request.
  void ensureOverview() {
    if (!_restoreComplete) {
      final restoreFuture = _restoreFuture;
      if (restoreFuture != null) {
        unawaited(
          restoreFuture.then((_) {
            if (_isDisposed) return;
            _ensureOverviewNow();
          }),
        );
        return;
      }
    }
    _ensureOverviewNow();
  }

  void _ensureOverviewNow() {
    final key = _overviewKey();
    if (_autoOverviewKey == key) return;
    if (_history.isNotEmpty) {
      _autoOverviewKey = key;
      return;
    }
    if (state.value.isWaiting) return;
    _autoOverviewKey = key;
    sendMessage(_overviewRequestText());
  }

  @override
  void dispose() {
    _isDisposed = true;
    _restoreLoadTimer?.cancel();
    session.conversationState.removeListener(_syncHistoryWithConversation);
    exploreContext?.cityController.removeListener(_handleCityChanged);
    for (final snapshot in _history) {
      snapshot.dispose();
    }
    session.dispose();
    super.dispose();
  }

  String _contextForModel() {
    final context = exploreContext;
    return [
      if (context != null)
        context.toPromptContext()
      else
        _locationContextForModel(),
      itineraryController.toPromptContext(),
    ].join(' ');
  }

  /// Wipes the per-city conversation when the selected city changes: the old
  /// city's snapshots, surfaces, and model history would only mislead later
  /// turns. When explore is visible, a fresh overview generates immediately.
  void _handleCityChanged() {
    final key = _cityKeyFor(exploreContext?.cityController.value);
    if (key == _lastCityKey) return;
    _lastCityKey = key;

    _latestRequest = '';
    _autoOverviewKey = null;
    placeOverlayController?.clearSearchResults();
    placeOverlayController?.clearModelAnnotations();
    _clearAllHistory();
    unawaited(
      _sessionStore.clear().catchError(
        (Object error, StackTrace stackTrace) {
          debugPrint('Failed to clear explore session: $error');
          debugPrintStack(stackTrace: stackTrace);
        },
      ),
    );
    notifyListeners();

    // An old-city turn may still be in flight; when it completes it appends
    // its snapshot AFTER the eager clear above. The reset waits for it in
    // the send queue, so clearing again in its continuation catches that
    // trailing snapshot before the fresh overview generates.
    unawaited(
      session.resetConversation().then((_) {
        if (_isDisposed) return;
        // A newer city change supersedes this continuation.
        if (_cityKeyFor(exploreContext?.cityController.value) != key) return;
        _clearAllHistory();
        notifyListeners();
        if (_isActive) {
          _autoOverviewKey = _overviewKey();
          sendMessage(_overviewRequestText());
        }
      }),
    );
  }

  void _clearAllHistory() {
    _historyIndex = -1;
    _disposeForwardHistory();
  }

  String _overviewKey() =>
      _cityKeyFor(exploreContext?.cityController.value) ?? 'no-city';

  String _overviewRequestText() {
    final city = exploreContext?.cityController.value;
    if (city == null) {
      return 'Generate my personalized Explore overview. No city is selected '
          'yet, so include options asking me to pick a city or use my '
          'location.';
    }
    return 'Generate my personalized Explore overview for '
        '${city.displayLabel} right now, using my context.';
  }

  static String? _cityKeyFor(SelectedCity? city) {
    if (city == null) return null;
    return '${city.name}|${city.latitude.toStringAsFixed(3)}|'
        '${city.longitude.toStringAsFixed(3)}';
  }

  String? _sessionCityKey() {
    final cityKey = _cityKeyFor(exploreContext?.cityController.value);
    if (cityKey != null) return cityKey;
    if (exploreContext != null) return null;
    final coordinate = _locationListenable.value.fix?.coordinate;
    if (coordinate == null) return null;
    return '${coordinate.latitude.toStringAsFixed(3)},'
        '${coordinate.longitude.toStringAsFixed(3)}';
  }

  /// Loads the stored session, giving up after [_restoreLoadTimeout] and
  /// resolving to null instead of waiting forever. Cancels its internal
  /// timer as soon as the load settles (or the controller is disposed),
  /// so no timer is ever left pending.
  Future<StoredExploreSession?> _loadStoredSessionWithTimeout() {
    final completer = Completer<StoredExploreSession?>();
    _restoreLoadTimer = Timer(_restoreLoadTimeout, () {
      _restoreLoadTimer = null;
      if (!completer.isCompleted) completer.complete(null);
    });
    unawaited(
      _sessionStore.load().then(
        (value) {
          _restoreLoadTimer?.cancel();
          _restoreLoadTimer = null;
          if (!completer.isCompleted) completer.complete(value);
        },
        onError: (Object error, StackTrace stackTrace) {
          _restoreLoadTimer?.cancel();
          _restoreLoadTimer = null;
          if (!completer.isCompleted) {
            completer.completeError(error, stackTrace);
          }
        },
      ),
    );
    return completer.future;
  }

  Future<bool> _restoreSession(String cityKey) async {
    try {
      final stored = await _loadStoredSessionWithTimeout();
      if (_isDisposed) return false;
      if (stored == null || stored.cityKey != cityKey) return false;
      if (_sessionCityKey() != cityKey) return false;

      _latestRequest = stored.latestRequest;
      final restored = await session.restoreConversation(stored.history);
      if (_isDisposed) return false;
      if (_sessionCityKey() != cityKey) return false;

      if (restored) {
        _autoOverviewKey = _overviewKey();
        return true;
      }
      _latestRequest = '';
      return false;
    } on Object catch (error, stackTrace) {
      debugPrint('Failed to restore explore session: $error');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    } finally {
      _restoreComplete = true;
    }
  }

  String _locationContextForModel() {
    return _locationListenable.value.promptContext ??
        'User location snapshot: unavailable (location has not been shared). '
            "Do not infer the user's current neighborhood.";
  }

  void _syncHistoryWithConversation() {
    if (_isDisposed) return;

    final sessionState = session.conversationState.value;
    if (sessionState.isWaiting || sessionState.surfaces.isEmpty) return;

    final surfaceId = sessionState.surfaces.last;
    final liveContext = session.contextFor(surfaceId);
    final definition = liveContext.definition.value;
    if (definition == null || !definition.components.containsKey('root')) {
      return;
    }

    final signature = jsonEncode(definition.toJson());
    if (_history.isNotEmpty && _history.last.signature == signature) {
      if (_historyIndex != _history.length - 1) {
        _historyIndex = _history.length - 1;
        notifyListeners();
      }
      return;
    }

    final snapshot = ExploreSurfaceSnapshot._(
      request: _latestRequest,
      signature: signature,
      context: _SnapshotSurfaceContext(
        surfaceId: surfaceId,
        definition: SurfaceDefinition.fromJson(definition.toJson()),
        catalog: _catalog,
        dataModel: liveContext.dataModel,
        onUiEvent: session.handleUiEvent,
        onError: liveContext.reportError,
      ),
    );

    _disposeForwardHistory();
    _history.add(snapshot);
    _historyIndex = _history.length - 1;
    notifyListeners();
    _persistSession();
  }

  void _persistSession() {
    final cityKey = _sessionCityKey();
    if (cityKey == null) return;
    unawaited(
      _sessionStore
          .save(
            StoredExploreSession(
              cityKey: cityKey,
              latestRequest: _latestRequest,
              history: List.of(_modelClient.history),
            ),
          )
          .catchError((Object error, StackTrace stackTrace) {
            debugPrint('Failed to save explore session: $error');
            debugPrintStack(stackTrace: stackTrace);
          }),
    );
  }

  void _truncateForwardHistory() {
    if (_historyIndex < 0 || _historyIndex >= _history.length - 1) return;
    _disposeForwardHistory();
    notifyListeners();
  }

  void _disposeForwardHistory() {
    final keepCount = _historyIndex + 1;
    if (keepCount >= _history.length) return;

    for (final snapshot in _history.skip(keepCount)) {
      snapshot.dispose();
    }
    _history.removeRange(keepCount, _history.length);
  }
}

/// A frozen copy of a generated explore result, so Back can re-render an
/// earlier surface even after the live registry has moved on.
class ExploreSurfaceSnapshot {
  ExploreSurfaceSnapshot._({
    required this.request,
    required this.signature,
    required this._context,
  });

  /// The request that produced this result.
  final String request;

  /// Content signature used to dedupe consecutive identical results.
  final String signature;

  final _SnapshotSurfaceContext _context;

  /// The render context to pass to a [Surface] widget.
  SurfaceContext get surfaceContext => _context;

  void dispose() {
    _context.dispose();
  }
}

class _SnapshotSurfaceContext implements SurfaceContext {
  _SnapshotSurfaceContext({
    required this.surfaceId,
    required SurfaceDefinition definition,
    required this._catalog,
    required this.dataModel,
    required this._onUiEvent,
    required this._onError,
  }) : _definition = ValueNotifier(definition);

  final ValueNotifier<SurfaceDefinition?> _definition;
  final Catalog _catalog;
  final void Function(UiEvent event) _onUiEvent;
  final void Function(Object error, StackTrace? stackTrace) _onError;

  @override
  final String surfaceId;

  @override
  final DataModel dataModel;

  @override
  ValueListenable<SurfaceDefinition?> get definition => _definition;

  @override
  Catalog? get catalog => _catalog;

  @override
  void handleUiEvent(UiEvent event) {
    _onUiEvent(event);
  }

  @override
  void reportError(Object error, StackTrace? stack) {
    _onError(error, stack);
  }

  void dispose() {
    _definition.dispose();
  }
}
