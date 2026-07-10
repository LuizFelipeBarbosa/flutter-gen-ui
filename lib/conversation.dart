import 'dart:async';
import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/catalog.dart' as default_catalog;
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/prompt.dart' as default_prompt;
import 'package:flutter/foundation.dart';
import 'package:genui/genui.dart';

typedef GenUiCatalogBuilder = Catalog Function();
typedef GenUiContextProvider = String? Function();

/// Why a generation turn produced no usable surface.
enum GenUiTurnErrorKind {
  /// Required model configuration, such as an API key, is missing or invalid.
  config,

  /// The model call timed out (connect or mid-stream stall).
  timeout,

  /// The model service could not be reached or rejected the request.
  api,

  /// The model answered, but not with renderable A2UI (prose, malformed
  /// JSON, failed validation, or a truncated response).
  invalidResponse,
}

/// Terminal failure of a generation turn, reported after retries ran out.
@immutable
class GenUiTurnError {
  const GenUiTurnError({required this.kind, required this.message});

  final GenUiTurnErrorKind kind;
  final String message;
}

/// Snapshot of a session: active surfaces, waiting and degradation flags, the
/// latest prose answer, and the last turn's terminal error (if any).
@immutable
class GenUiSessionState {
  const GenUiSessionState({
    this.surfaces = const [],
    this.isWaiting = false,
    this.isDegraded = false,
    this.latestText = '',
    this.error,
  });

  /// Ids of the currently active surfaces, oldest first.
  final List<String> surfaces;

  /// Whether a generation turn (including its retry) is in flight.
  final bool isWaiting;

  /// Whether the rendered surface was accepted with incomplete details.
  final bool isDegraded;

  /// Prose text from the most recent turn, kept when the model answered in
  /// plain text instead of A2UI so the UI can still show the answer.
  final String latestText;

  /// The most recent turn's terminal failure; null after a usable turn.
  final GenUiTurnError? error;

  GenUiSessionState copyWith({
    List<String>? surfaces,
    bool? isWaiting,
    bool? isDegraded,
    String? latestText,
    GenUiTurnError? error,
    bool clearError = false,
  }) {
    return GenUiSessionState(
      surfaces: surfaces ?? this.surfaces,
      isWaiting: isWaiting ?? this.isWaiting,
      isDegraded: isDegraded ?? this.isDegraded,
      latestText: latestText ?? this.latestText,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

/// Owns the GenUI pipeline for a single screen and disposes it as a unit.
///
/// This deliberately does NOT use the genui package's `Conversation` +
/// `A2uiTransportAdapter` facades. They share one parser buffer across the
/// whole session (a truncated turn poisons every later turn), drop parser
/// errors on an unlistened stream, and wire `SurfaceController.onSubmit`
/// straight back into a new model request — so a validation failure fires an
/// invisible "repair" turn that bypasses the send queue and can loop. Instead
/// the session runs an app-owned turn loop:
///
/// - each attempt parses its complete response in one synchronous pass
///   ([parseA2uiResponse]), so parse state can never leak between turns;
/// - a turn only counts as usable when the model stream completed and the
///   whole response was valid A2UI yielding a surface with a "root"
///   component that validates against the catalog;
/// - a failed attempt is rolled back (model history and any half-created
///   surfaces) and silently retried once with a corrective instruction;
/// - a failed retry becomes either a plain-answer success or a
///   [GenUiTurnError], instead of silently reverting to idle.
class GenUiSession {
  GenUiSession({
    required ModelClient Function({required String systemPrompt})
    modelClientBuilder,
    GenUiCatalogBuilder? catalogBuilder,
    String systemPrompt = default_prompt.systemPrompt,
    GenUiContextProvider? contextProvider,
    DateTime Function()? currentTime,
    this.maxAttemptsPerTurn = 2,
  }) : assert(maxAttemptsPerTurn >= 1, 'A turn needs at least one attempt.'),
       _contextProvider = contextProvider ?? _emptyContext,
       _currentTime = currentTime ?? DateTime.now {
    _catalog = (catalogBuilder ?? default_catalog.buildCatalog)();
    _controller = SurfaceController(catalogs: [_catalog]);
    _modelClient = modelClientBuilder(
      systemPrompt: buildGenUiSystemPrompt(
        catalog: _catalog,
        appPrompt: systemPrompt,
      ),
    );

    _surfaceUpdatesSub = _controller.surfaceUpdates.listen(_onSurfaceUpdate);
    _submitSub = _controller.onSubmit.listen(_onControllerSubmit);
  }

  /// Once ModelClient.history grows past this many entries, prune it back
  /// down to [_historyKeepMessages] at the start of the next turn.
  static const _historyPruneThreshold = 48;

  /// How many trailing history entries survive a prune. Comfortably above
  /// InceptionModelClient's serialization window (12 messages / ≈6 turns
  /// default) so a prune never changes what's actually sent to the model —
  /// outgoing requests are byte-identical before and after.
  static const _historyKeepMessages = 24;

  /// How many model attempts a single turn may use before reporting an error.
  final int maxAttemptsPerTurn;

  late final Catalog _catalog;
  late final SurfaceController _controller;
  late final ModelClient _modelClient;
  final GenUiContextProvider _contextProvider;
  final DateTime Function() _currentTime;

  final _state = ValueNotifier<GenUiSessionState>(const GenUiSessionState());
  StreamSubscription<SurfaceUpdate>? _surfaceUpdatesSub;
  StreamSubscription<ChatMessage>? _submitSub;
  Future<void> _sendQueue = Future<void>.value();
  ChatMessage? _lastMessage;
  bool _isDisposed = false;

  /// The current state of the session: surfaces, waiting flag, prose, error.
  ValueListenable<GenUiSessionState> get conversationState => _state;

  /// The raw text of the in-flight (or most recently completed) model turn,
  /// live-updating as the response streams in. Cosmetic only — never parse
  /// A2UI/JSON out of this; use it purely for string-based progress signals.
  ValueListenable<String> get liveResponse => _modelClient.latestResponse;

  /// Sends a user message to the model and starts a generation turn.
  ///
  /// Turns are serialized through a queue so simultaneous taps or handoffs
  /// never interleave two model streams into one parser or mutate the shared
  /// model history concurrently. Surface-tap requests coming back through
  /// [SurfaceController.onSubmit] go through the same queue.
  Future<void> sendMessage(String text) {
    final request = text.trim();
    if (request.isEmpty) return Future<void>.value();
    return _enqueueTurn(ChatMessage.user(request));
  }

  /// Re-runs the most recent request (typed or surface tap) from scratch.
  void retryLast() {
    final message = _lastMessage;
    if (message == null) return;
    unawaited(_enqueueTurn(message));
  }

  /// Forwards a UI event into the live GenUI controller.
  void handleUiEvent(UiEvent event) => _controller.handleUiEvent(event);

  /// Clears the conversation: model history, active surfaces, and state.
  ///
  /// Used when the conversation's grounding context changes wholesale (e.g.
  /// the explore city switches), so stale places, routes, and surfaces can't
  /// leak into later turns. Runs through the send queue so it never
  /// interleaves with an in-flight turn, and keeps the session itself alive —
  /// callers hold on to their catalog, model client, and listeners.
  Future<void> resetConversation() {
    final reset = _sendQueue.then((_) async {
      if (_isDisposed) return;
      for (final surfaceId in List.of(_controller.activeSurfaceIds)) {
        _controller.handleMessage(DeleteSurface(surfaceId: surfaceId));
      }
      _modelClient.history.clear();
      _lastMessage = null;
      _setState((_) => const GenUiSessionState());
    });

    _sendQueue = reset.catchError((Object error, StackTrace stackTrace) {
      debugPrint('GenUI reset failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    });

    return reset;
  }

  /// Restores model history and rebuilds the latest model-generated surface.
  Future<bool> restoreConversation(List<ModelMessage> history) {
    final completer = Completer<bool>();
    final restore = _sendQueue.then((_) async {
      if (_isDisposed) {
        completer.complete(false);
        return;
      }
      completer.complete(_restoreConversationNow(history));
    });

    _sendQueue = restore.catchError((Object error, StackTrace stackTrace) {
      debugPrint('GenUI restore failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!completer.isCompleted) completer.complete(false);
    });

    return completer.future;
  }

  bool _restoreConversationNow(List<ModelMessage> history) {
    try {
      for (final surfaceId in List.of(_controller.activeSurfaceIds)) {
        _controller.handleMessage(DeleteSurface(surfaceId: surfaceId));
      }
      _modelClient.history
        ..clear()
        ..addAll(history);

      ModelMessage? latestModelMessage;
      for (final message in history.reversed) {
        if (message.role == MessageRole.model) {
          latestModelMessage = message;
          break;
        }
      }
      if (latestModelMessage == null) {
        _resetForFailedRestore();
        return false;
      }

      final parsed = parseA2uiResponse(latestModelMessage.text);
      final touchedIds = <String>{};
      for (final message in parsed.messages) {
        touchedIds.add(_surfaceIdOf(message));
        _controller.handleMessage(message);
      }

      var hasRoot = false;
      String? validationMessage;
      for (final surfaceId in touchedIds) {
        final definition = _controller.registry.getSurface(surfaceId);
        if (definition == null) continue;
        if (definition.components.containsKey('root')) hasRoot = true;
        try {
          definition.validate(_catalog.definition);
        } on A2uiValidationException catch (error) {
          validationMessage ??= error.message;
        }
      }

      if (!hasRoot || validationMessage != null) {
        _resetForFailedRestore();
        return false;
      }

      _lastMessage = null;
      _setState(
        (_) => GenUiSessionState(
          surfaces: List.of(_controller.activeSurfaceIds),
        ),
      );
      return true;
    } on Object {
      _resetForFailedRestore();
      return false;
    }
  }

  void _resetForFailedRestore() {
    for (final surfaceId in List.of(_controller.activeSurfaceIds)) {
      _controller.handleMessage(DeleteSurface(surfaceId: surfaceId));
    }
    _modelClient.history.clear();
    _lastMessage = null;
    _setState((_) => const GenUiSessionState());
  }

  /// Looks up the render context for a surface by its id.
  ///
  /// Pass the result to a [Surface] widget to render that surface. Surface
  /// ids come from [GenUiSessionState.surfaces].
  SurfaceContext contextFor(String surfaceId) =>
      _controller.contextFor(surfaceId);

  /// Disposes the whole pipeline: controller, subscriptions, model client.
  void dispose() {
    _isDisposed = true;
    unawaited(_surfaceUpdatesSub?.cancel());
    unawaited(_submitSub?.cancel());
    _controller.dispose();
    _modelClient.dispose();
    _state.dispose();
  }

  // ---------------------------------------------------------------------
  // Turn loop
  // ---------------------------------------------------------------------

  Future<void> _enqueueTurn(ChatMessage message) {
    final send = _sendQueue.then((_) async {
      if (_isDisposed) return;
      await _runTurn(message);
    });

    _sendQueue = send.catchError((Object error, StackTrace stackTrace) {
      debugPrint('GenUI send failed: $error');
      debugPrintStack(stackTrace: stackTrace);
    });

    return send;
  }

  Future<void> _runTurn(ChatMessage message) async {
    // Prune stale history at a turn boundary, and ONLY here — never inside
    // _runAttempt or the model client. The send queue guarantees no turn is
    // in flight when a new one starts, so this is the one point where no
    // rollback mark (`historyMark`, captured just below) yet exists for the
    // turn about to run; pruning after that point could shift indices out
    // from under an in-progress rollback.
    final history = _modelClient.history;
    if (history.length > _historyPruneThreshold) {
      var cut = history.length - _historyKeepMessages;
      // Never let the kept slice start with an orphaned model turn — mirrors
      // InceptionModelClient.windowedHistory's rule, but unlike that method
      // (called after the new user turn is already appended, so its window
      // always ends on a fresh user message) this runs before the new turn's
      // messages exist, so the existing history can legitimately end on a
      // model message; advance all the way to history.length if needed
      // rather than stopping one short.
      while (cut < history.length && history[cut].role == MessageRole.model) {
        cut++;
      }
      history.removeRange(0, cut);
    }

    _lastMessage = message;
    _setState(
      (s) => s.copyWith(
        isWaiting: true,
        isDegraded: false,
        latestText: '',
        clearError: true,
      ),
    );

    final prompt = _promptFor(
      message,
      currentTime: _currentTime(),
      contextText: _contextProvider(),
    );

    final historyMark = _modelClient.history.length;
    _TurnAttempt? attempt;

    for (
      var attemptIndex = 1;
      attemptIndex <= maxAttemptsPerTurn;
      attemptIndex++
    ) {
      final attemptPrompt = attemptIndex == 1
          ? prompt
          : _retryPromptFor(prompt, attempt!);
      attempt = await _runAttempt(attemptPrompt);
      if (_isDisposed) return;

      if (attempt.isUsable) {
        if (attemptIndex > 1) {
          // The retry succeeded with a corrective suffix; keep the clean
          // original request in history so it can't confuse later turns.
          _modelClient.history[historyMark] = ModelMessage.user(prompt);
        }
        _setState(
          (s) => s.copyWith(
            surfaces: List.of(_controller.activeSurfaceIds),
            isWaiting: false,
            clearError: true,
          ),
        );
        return;
      }

      final isLastAttempt = attemptIndex == maxAttemptsPerTurn;
      if (isLastAttempt && attempt.hasRoot) {
        // Rendered but imperfect (failed validation, leftover prose, or a
        // stream that died after the root arrived): a degraded surface beats
        // an error card, so accept it rather than discard visible content.
        _setState(
          (s) => s.copyWith(
            surfaces: List.of(_controller.activeSurfaceIds),
            isWaiting: false,
            isDegraded: true,
            clearError: true,
          ),
        );
        return;
      }

      // Roll back everything the failed attempt produced: half-created
      // surfaces would render blank, and a broken model turn left in history
      // teaches the model the wrong output format on every later turn.
      for (final surfaceId in attempt.createdSurfaceIds) {
        _controller.handleMessage(DeleteSurface(surfaceId: surfaceId));
      }
      _modelClient.history.removeRange(
        historyMark,
        _modelClient.history.length,
      );
      if (attempt.streamError is ModelConfigurationException) break;
    }

    final finalAttempt = attempt!;
    final isPlainAnswer =
        finalAttempt.streamError == null &&
        finalAttempt.parseError == null &&
        !finalAttempt.hasRoot &&
        finalAttempt.text.isNotEmpty;
    if (isPlainAnswer) {
      _setState(
        (s) => s.copyWith(
          surfaces: List.of(_controller.activeSurfaceIds),
          isWaiting: false,
          latestText: finalAttempt.text,
          clearError: true,
        ),
      );
      return;
    }

    _setState(
      (s) => s.copyWith(
        surfaces: List.of(_controller.activeSurfaceIds),
        isWaiting: false,
        latestText: finalAttempt.text,
        error: _errorFor(finalAttempt),
      ),
    );
  }

  Future<_TurnAttempt> _runAttempt(String prompt) async {
    final beforeIds = Set.of(_controller.activeSurfaceIds);
    final touchedIds = <String>{};
    final response = StringBuffer();

    Object? streamError;
    try {
      await _modelClient.sendMessage(prompt).forEach(response.write);
    } on Object catch (error) {
      streamError = error;
    }

    // The UI shows a skeleton until the turn completes, so nothing is lost by
    // parsing the finished response in one synchronous pass — and the outcome
    // check below can read the registry directly with no stream races.
    final parsed = parseA2uiResponse(response.toString());
    for (final message in parsed.messages) {
      touchedIds.add(_surfaceIdOf(message));
      _controller.handleMessage(message);
    }

    var hasRoot = false;
    String? validationMessage;
    for (final surfaceId in touchedIds) {
      final definition = _controller.registry.getSurface(surfaceId);
      if (definition == null) continue;
      if (definition.components.containsKey('root')) hasRoot = true;
      try {
        definition.validate(_catalog.definition);
      } on A2uiValidationException catch (error) {
        validationMessage ??= error.message;
      }
    }

    return _TurnAttempt(
      // Only surfaces this attempt opened can be rolled back safely; a reused
      // surface keeps whatever the attempt merged into it.
      createdSurfaceIds: touchedIds
          .where((id) => !beforeIds.contains(id))
          .toList(),
      hasRoot: hasRoot,
      validationMessage: validationMessage,
      parseError: parsed.firstError,
      streamError: streamError,
      text: parsed.text.trim(),
    );
  }

  static String _surfaceIdOf(A2uiMessage message) => switch (message) {
    CreateSurface(:final surfaceId) => surfaceId,
    UpdateComponents(:final surfaceId) => surfaceId,
    UpdateDataModel(:final surfaceId) => surfaceId,
    DeleteSurface(:final surfaceId) => surfaceId,
  };

  String _retryPromptFor(String prompt, _TurnAttempt failed) {
    // Transient transport failures retry the request unchanged; only format
    // failures get the corrective suffix.
    if (failed.streamError is TimeoutException) return prompt;
    if (failed.streamError != null &&
        failed.streamError is! ModelResponseTruncatedException) {
      return prompt;
    }

    final detail = StringBuffer();
    if (failed.validationMessage != null) {
      detail.write(' Validation error: ${failed.validationMessage}.');
    }
    if (failed.streamError is ModelResponseTruncatedException) {
      detail.write(
        ' The previous response was cut off; keep this one much shorter.',
      );
    }

    return '$prompt\n\n'
        'IMPORTANT: Your previous reply was not valid A2UI and was '
        'discarded.$detail Reply with exactly one fenced json code block '
        'containing a single JSON array: first a createSurface message with '
        'a new unique surfaceId, then an updateComponents message whose '
        'components include one with id "root". No text outside the code '
        'block.';
  }

  GenUiTurnError _errorFor(_TurnAttempt attempt) {
    final streamError = attempt.streamError;
    if (streamError is ModelConfigurationException) {
      return GenUiTurnError(
        kind: GenUiTurnErrorKind.config,
        message: streamError.message,
      );
    }
    if (streamError is TimeoutException) {
      return const GenUiTurnError(
        kind: GenUiTurnErrorKind.timeout,
        message: 'The request timed out before a result arrived.',
      );
    }
    if (streamError is ModelResponseTruncatedException) {
      return const GenUiTurnError(
        kind: GenUiTurnErrorKind.invalidResponse,
        message: 'The response was cut off before it finished.',
      );
    }
    if (streamError != null) {
      return GenUiTurnError(
        kind: GenUiTurnErrorKind.api,
        message: '$streamError',
      );
    }
    if (attempt.validationMessage != null) {
      return GenUiTurnError(
        kind: GenUiTurnErrorKind.invalidResponse,
        message:
            'The generated cards were invalid: '
            '${attempt.validationMessage}',
      );
    }
    if (attempt.parseError != null) {
      return const GenUiTurnError(
        kind: GenUiTurnErrorKind.invalidResponse,
        message: 'The response contained malformed A2UI JSON.',
      );
    }
    if (attempt.text.isNotEmpty) {
      return const GenUiTurnError(
        kind: GenUiTurnErrorKind.invalidResponse,
        message: 'The model answered in text instead of cards.',
      );
    }
    return const GenUiTurnError(
      kind: GenUiTurnErrorKind.invalidResponse,
      message: 'The model returned an empty response.',
    );
  }

  // ---------------------------------------------------------------------
  // Controller plumbing
  // ---------------------------------------------------------------------

  void _onSurfaceUpdate(SurfaceUpdate update) {
    if (_isDisposed) return;
    _setState(
      (s) => s.copyWith(surfaces: List.of(_controller.activeSurfaceIds)),
    );
  }

  /// Routes [SurfaceController.onSubmit] payloads.
  ///
  /// User taps (an `action` payload) become normal queued turns. Validation
  /// reports (an `error` payload, produced by the controller's auto-repair
  /// path) are logged and dropped: the turn loop already detects invalid
  /// surfaces itself and retries with a corrective prompt, so forwarding the
  /// repair request would fire a duplicate, queue-bypassing model turn.
  void _onControllerSubmit(ChatMessage message) {
    if (_isDisposed) return;
    final isErrorReport = message.parts.uiInteractionParts.any((part) {
      try {
        final decoded = jsonDecode(part.interaction);
        return decoded is Map && decoded.containsKey('error');
      } on FormatException {
        return false;
      }
    });

    if (isErrorReport) {
      debugPrint('GenUI validation report dropped: ${message.parts}');
      return;
    }

    unawaited(_enqueueTurn(message));
  }

  void _setState(GenUiSessionState Function(GenUiSessionState) update) {
    if (_isDisposed) return;
    _state.value = update(_state.value);
  }

  // ---------------------------------------------------------------------
  // Prompt assembly
  // ---------------------------------------------------------------------

  /// Builds the text turn sent to the model from a conversation message.
  ///
  /// Typed messages carry their content as text. Messages from surface
  /// interactions (e.g. a button tap) instead carry their payload as a
  /// [UiInteractionPart] whose JSON describes the action, and have no text.
  /// Forwarding only [ChatMessage.text] would send the model an empty turn,
  /// so it loses all context for the interaction and replies with plain text
  /// instead of new A2UI. Falling back to the interaction JSON keeps the
  /// model aware of what the user did. The same current-time wrapper is
  /// applied to both paths so typed requests and surface interactions get
  /// matching temporal context.
  static String _promptFor(
    ChatMessage message, {
    required DateTime currentTime,
    String? contextText,
  }) {
    final request = _requestTextFor(message);
    final normalizedContext = _normalizeContext(contextText);

    final prompt = StringBuffer(
      'Current time is ${_formatTime(currentTime)}.',
    );
    if (normalizedContext != null) {
      prompt.write(' Context: ${_sentence(normalizedContext)}');
    }
    prompt.write(' Request: $request');

    return prompt.toString();
  }

  static String _requestTextFor(ChatMessage message) {
    if (message.text.trim().isNotEmpty) return message.text.trim();
    return message.parts.uiInteractionParts
        .map((part) => part.interaction)
        .join('\n');
  }

  static String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String? _normalizeContext(String? contextText) {
    final normalized = contextText?.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized == null || normalized.isEmpty) return null;
    return normalized;
  }

  static String _sentence(String text) {
    if (RegExp(r'[.!?]$').hasMatch(text)) return text;
    return '$text.';
  }

  static String? _emptyContext() => null;
}

/// What one model attempt produced, used to decide success, retry, or error.
class _TurnAttempt {
  const _TurnAttempt({
    required this.createdSurfaceIds,
    required this.hasRoot,
    required this.validationMessage,
    required this.parseError,
    required this.streamError,
    required this.text,
  });

  final List<String> createdSurfaceIds;
  final bool hasRoot;
  final String? validationMessage;
  final Object? parseError;
  final Object? streamError;
  final String text;

  /// A usable attempt streamed to completion and contained nothing but valid
  /// A2UI that produced a rooted, catalog-valid surface. Anything less — a
  /// stream failure, an invalid message envelope, leftover prose — means part
  /// of the intended UI may be missing, so the turn loop rolls the attempt
  /// back and retries instead of reporting success on a partial surface.
  bool get isUsable =>
      streamError == null &&
      parseError == null &&
      validationMessage == null &&
      text.isEmpty &&
      hasRoot;
}
