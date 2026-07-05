import 'dart:async';
import 'dart:convert';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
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
    ModelClient Function({required String systemPrompt})? modelClientBuilder,
  }) {
    session = GenUiSession(
      catalogBuilder: () => _catalog,
      systemPrompt: exploreSystemPrompt,
      contextProvider: _contextForModel,
      modelClientBuilder: modelClientBuilder ?? InceptionModelClient.new,
    );

    // The session updates its surface registry synchronously before flipping
    // isWaiting, so reading definitions straight from the registry on state
    // changes is deterministic - no stream-event races.
    session.conversationState.addListener(_syncHistoryWithConversation);
  }

  final ValueListenable<LocationSnapshot> _locationListenable;

  /// The shared itinerary; exposed so sheet content can build its action
  /// delegate against the same instance.
  final ItineraryController itineraryController;
  final MapPlaceOverlayController? placeOverlayController;

  late final Catalog _catalog = buildExploreCatalog();

  /// The explore GenUI session; lives as long as the controller.
  late final GenUiSession session;

  final _history = <ExploreSurfaceSnapshot>[];
  int _historyIndex = -1;
  String _latestRequest = '';
  bool _isDisposed = false;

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
    unawaited(session.sendMessage(request));
    notifyListeners();
  }

  /// Steps back to the previous generated result.
  void goBack() {
    if (_historyIndex <= 0) return;
    _historyIndex--;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    session.conversationState.removeListener(_syncHistoryWithConversation);
    for (final snapshot in _history) {
      snapshot.dispose();
    }
    session.dispose();
    super.dispose();
  }

  String _contextForModel() {
    return [
      _locationContextForModel(),
      itineraryController.toPromptContext(),
    ].join(' ');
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
