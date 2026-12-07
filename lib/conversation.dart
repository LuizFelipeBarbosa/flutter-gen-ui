import 'dart:async';
import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/catalog.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/genui_tools.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/prompt.dart' as p;
import 'package:bayhop/util/json.dart';
import 'package:flutter/foundation.dart';
import 'package:genui/genui.dart';

typedef GenUiCatalogBuilder = Catalog Function();
typedef GenUiContextProvider = String? Function();

enum GenUiTurnErrorKind { config, timeout, api, invalidResponse }

@immutable
class GenUiTurnError {
  const GenUiTurnError({required this.kind, required this.message});
  final GenUiTurnErrorKind kind;
  final String message;
}

@immutable
class GenUiSessionState {
  const GenUiSessionState({
    this.surfaces = const [],
    this.isWaiting = false,
    this.isStreamingSurface = false,
    this.isDegraded = false,
    this.latestText = '',
    this.statusMessage,
    this.error,
  });
  final List<String> surfaces;
  final bool isWaiting;
  final bool isStreamingSurface;
  final bool isDegraded;
  final String latestText;
  final String? statusMessage;
  final GenUiTurnError? error;

  GenUiSessionState copyWith({
    List<String>? surfaces,
    bool? isWaiting,
    bool? isStreamingSurface,
    bool? isDegraded,
    String? latestText,
    String? statusMessage,
    bool clearStatusMessage = false,
    GenUiTurnError? error,
    bool clearError = false,
  }) => .new(
    surfaces: surfaces ?? this.surfaces,
    isWaiting: isWaiting ?? this.isWaiting,
    isStreamingSurface: isStreamingSurface ?? this.isStreamingSurface,
    isDegraded: isDegraded ?? this.isDegraded,
    latestText: latestText ?? this.latestText,
    statusMessage: clearStatusMessage
        ? null
        : (statusMessage ?? this.statusMessage),
    error: clearError ? null : (error ?? this.error),
  );
}

typedef _Attempt = ({
  List<String> created,
  Set<String> touched,
  bool root,
  String? val,
  Object? parse,
  Object? err,
  String text,
});

typedef _SurfaceSnapshot = ({
  Map<String, SurfaceDefinition> definitions,
  Map<String, Object?> dataModels,
});

/// App-owned GenUI turn pipeline: optional tool grounding, progressive
/// streaming, DataModel + in-place surface patching, snapshot rollback, retry.
class GenUiSession {
  GenUiSession({
    required ModelClient Function({required String systemPrompt})
    modelClientBuilder,
    GenUiCatalogBuilder? catalogBuilder,
    String systemPrompt = p.systemPrompt,
    this._contextProvider,
    this.tools = const [],
    this.maxToolRounds = 2,
    this.toolTimeout = const Duration(seconds: 6),
    DateTime Function()? currentTime,
    this.maxAttemptsPerTurn = 2,
    this.maxRetainedSurfaces = 24,
  }) : assert(maxAttemptsPerTurn >= 1, 'A turn needs at least one attempt.'),
       assert(maxRetainedSurfaces >= 1, 'Must retain at least one surface.'),
       _now = currentTime ?? DateTime.now,
       _catalog = (catalogBuilder ?? buildCatalog)() {
    _client = modelClientBuilder(
      systemPrompt: buildGenUiSystemPrompt(
        catalog: _catalog,
        appPrompt: systemPrompt,
      ),
    );
    _surfaceSub = _ctrl.surfaceUpdates.listen(_onSurfaceUpdate);
    _submitSub = _ctrl.onSubmit.listen(_onControllerSubmit);
  }

  final int maxAttemptsPerTurn;
  final int maxRetainedSurfaces;
  final List<GenUiTool> tools;
  final int maxToolRounds;
  final Duration toolTimeout;
  final Catalog _catalog;
  late final SurfaceController _ctrl = .new(catalogs: [_catalog]);
  late final ModelClient _client;
  final GenUiContextProvider? _contextProvider;
  final DateTime Function() _now;
  final ValueNotifier<GenUiSessionState> _state = ValueNotifier(const .new());
  StreamSubscription<SurfaceUpdate>? _surfaceSub;
  StreamSubscription<ChatMessage>? _submitSub;
  Future<void> _sendQueue = .value();
  ChatMessage? _lastMessage;
  ({int historyMark, List<String> created})? _degradedTurn;
  int _surfaceEpoch = 0;
  bool _isDisposed = false;
  bool _suppressUpdates = false;

  ValueListenable<GenUiSessionState> get conversationState => _state;
  ValueListenable<String> get liveResponse => _client.latestResponse;
  List<String> get _ids => .of(_ctrl.activeSurfaceIds);
  void handleUiEvent(UiEvent event) {
    if (!_isDisposed) _ctrl.handleUiEvent(event);
  }

  Future<void> resetConversation() => _enqueue('reset', _clear);
  SurfaceContext contextFor(String id) => _ctrl.contextFor(id);
  Future<bool> restoreConversation(List<ModelMessage> history) =>
      _enqueue('restore', () => _restoreNow(history)).then((v) => v ?? false);
  Future<void> sendMessage(String text) => text.trim().isEmpty
      ? .value()
      : _enqueue('send', () => _runTurn(.user(text.trim())));
  void retryLast() {
    if (_lastMessage case final m?) {
      unawaited(_enqueue('send', () => _runTurn(m, rollbackDegraded: true)));
    }
  }

  void dispose() {
    _isDisposed = true;
    unawaited(_surfaceSub?.cancel());
    unawaited(_submitSub?.cancel());
    _ctrl.dispose();
    _client.dispose();
    _state.dispose();
  }

  void _send(ChatMessage m) => unawaited(_enqueue('send', () => _runTurn(m)));
  void _set(GenUiSessionState next) {
    if (!_isDisposed) _state.value = next;
  }

  void _onSurfaceUpdate(SurfaceUpdate _) {
    if (!_suppressUpdates) _set(_state.value.copyWith(surfaces: _ids));
  }

  Future<T?> _enqueue<T>(String label, FutureOr<T> Function() work) {
    final job = _sendQueue.then<T?>((_) async => _isDisposed ? null : work());
    _sendQueue = job.then<void>(
      (_) {},
      onError: (Object e, StackTrace st) {
        debugPrint('GenUI $label failed: $e');
        debugPrintStack(stackTrace: st);
      },
    );
    return job;
  }

  void _delete(Iterable<String> ids) {
    for (final id in ids) {
      _ctrl.handleMessage(DeleteSurface(surfaceId: id));
    }
  }

  void _clear() {
    _delete(_ids);
    _client.history.clear();
    _lastMessage = null;
    _degradedTurn = null;
    _set(const .new());
  }

  _SurfaceSnapshot _captureSnapshot() {
    final defs = <String, SurfaceDefinition>{};
    final data = <String, Object?>{};
    for (final id in _ctrl.activeSurfaceIds) {
      if (_ctrl.registry.getSurface(id) case final def?) {
        defs[id] = SurfaceDefinition.fromJson(def.toJson());
      }
      final raw = _ctrl.store.getDataModel(id).getValue<Object?>(DataPath.root);
      if (raw != null) {
        try {
          data[id] = jsonDecode(jsonEncode(raw));
        } on Object {
          data[id] = raw;
        }
      }
    }
    return (definitions: defs, dataModels: data);
  }

  void _restoreSnapshot(_SurfaceSnapshot snap, Iterable<String> touched) {
    _suppressUpdates = true;
    try {
      for (final id in touched) {
        if (!snap.definitions.containsKey(id)) {
          _ctrl.handleMessage(DeleteSurface(surfaceId: id));
        }
      }
      for (final id in snap.definitions.keys) {
        final saved = snap.definitions[id]!;
        if (_ctrl.registry.getSurface(id) != null || touched.contains(id)) {
          _ctrl.registry.updateSurface(id, saved);
          _ctrl.store
              .getDataModel(id)
              .update(
                DataPath.root,
                snap.dataModels[id] ?? <String, Object?>{},
              );
        }
      }
    } finally {
      _suppressUpdates = false;
    }
  }

  String? _activeSurfaceHint() {
    final id = _ctrl.activeSurfaceIds.lastOrNull;
    if (id == null) return null;
    final def = _ctrl.registry.getSurface(id);
    if (def == null || def.components.isEmpty) return null;
    final compIds = def.components.keys.take(16).join(', ');
    return 'Active surface: $id (components: $compIds).';
  }

  bool _restoreNow(List<ModelMessage> history) {
    try {
      _clear();
      _client.history.addAll(history);
      final a = _apply(history.lastWhere((e) => e.role == .model).text);
      if (a.root && a.val == null) {
        _set(.new(surfaces: _ids));
        return true;
      }
    } on Object {
      // Fall through to clear partial state.
    }
    _clear();
    return false;
  }

  Future<void> _runTurn(
    ChatMessage message, {
    bool rollbackDegraded = false,
  }) async {
    final h = _client.history;
    if (rollbackDegraded) {
      if (_degradedTurn case final d?) {
        _delete(d.created);
        if (d.historyMark <= h.length) h.removeRange(d.historyMark, h.length);
      }
    }
    _degradedTurn = null;
    if (h.length > 48) {
      var cut = h.length - 24;
      while (cut < h.length && h[cut].role == .model) {
        cut++;
      }
      h.removeRange(0, cut);
    }
    _lastMessage = message;
    if (!_isDisposed) _client.latestResponse.value = '';
    _set(.new(surfaces: _ids, isWaiting: true));
    final prompt = _promptFor(
      message,
      _now(),
      _contextProvider?.call(),
      activeSurfaceHint: _activeSurfaceHint(),
    );
    final mark = h.length;
    _Attempt? attempt;
    for (var i = 1; i <= maxAttemptsPerTurn; i++) {
      final before = Set.of(_ctrl.activeSurfaceIds);
      final snap = _captureSnapshot();
      final streamedTouched = <String>{};
      final buf = StringBuffer();
      Object? err;
      try {
        final p = i == 1 ? prompt : _retryPrompt(prompt, attempt!);
        await _executeModelWithTools(p, buf, before, streamedTouched);
      } on Object catch (e) {
        err = e;
      }
      if (_isDisposed) return;

      // Reset any intermediate streamed partial surface back to the exact
      // pre-attempt snapshot before running authoritative final validation.
      if (streamedTouched.isNotEmpty) {
        _restoreSnapshot(snap, streamedTouched);
      }

      final a = attempt = _apply(buf.toString(), before: before, err: err);
      final isPurePatch =
          a.touched.isNotEmpty && a.touched.every(before.contains);
      final ok =
          a.root && a.text.isEmpty && (a.err ?? a.parse ?? a.val) == null;
      if (ok || (i == maxAttemptsPerTurn && a.root && !isPurePatch)) {
        if (i > 1 && mark < h.length) h[mark] = .user(prompt);
        _pruneSurfaces(keep: a.touched);
        if (!ok) {
          _degradedTurn = (historyMark: mark, created: a.created);
        }
        return _set(.new(surfaces: _ids, isDegraded: !ok));
      }
      _restoreSnapshot(snap, {...a.touched, ...streamedTouched});
      if (mark <= h.length) h.removeRange(mark, h.length);
      if (err is ModelConfigurationException) break;
      if (err is ModelApiException && !err.isRetryable) break;
    }
    final last = attempt!;
    final plain =
        !last.root && last.text.isNotEmpty && (last.err ?? last.parse) == null;
    final err = plain ? null : _errorFor(last);
    _set(.new(surfaces: _ids, latestText: last.text, error: err));
  }

  void _pruneSurfaces({Set<String> keep = const {}}) {
    final ids = _ids;
    final excess = ids.length - maxRetainedSurfaces;
    if (excess <= 0) return;
    final toRemove = <String>[];
    for (final id in ids) {
      if (toRemove.length >= excess) break;
      if (!keep.contains(id)) toRemove.add(id);
    }
    if (toRemove.isEmpty) return;
    _suppressUpdates = true;
    try {
      _delete(toRemove);
    } finally {
      _suppressUpdates = false;
    }
  }

  Future<void> _executeModelWithTools(
    String prompt,
    StringBuffer buf,
    Set<String> before,
    Set<String> streamedTouched,
  ) async {
    final toolByName = {for (final t in tools) t.definition.name: t};
    final toolDefs = [for (final t in tools) t.definition];
    final rounds = <ModelToolRound>[];
    final incParser = IncrementalA2uiParser();
    final streamRemapped = <String, String>{};
    var streamedRoot = false;

    for (var round = 0; round <= maxToolRounds; round++) {
      final allowTools = toolDefs.isNotEmpty && round < maxToolRounds;
      List<ModelToolCall>? pendingCalls;

      await for (final event in _client.sendTurn(
        prompt,
        tools: allowTools ? toolDefs : const [],
        toolRounds: rounds,
        appendUserToHistory: round == 0,
        appendModelToHistory: false,
      )) {
        if (_isDisposed) return;
        switch (event) {
          case ModelTextDelta(:final text):
            buf.write(text);
            final inc = incParser.addChunk(text);
            if (inc.isNotEmpty) {
              final hasRoot = _applyIncremental(
                inc,
                before,
                streamRemapped,
                streamedTouched,
              );
              if (hasRoot && !streamedRoot) {
                streamedRoot = true;
                _set(
                  _state.value.copyWith(
                    surfaces: _ids,
                    isWaiting: true,
                    isStreamingSurface: true,
                    clearStatusMessage: true,
                  ),
                );
              } else if (hasRoot) {
                _set(
                  _state.value.copyWith(
                    surfaces: _ids,
                    isWaiting: true,
                    isStreamingSurface: true,
                  ),
                );
              }
            }
          case ModelToolCallsRequested(:final calls):
            pendingCalls = calls;
        }
      }

      if (pendingCalls == null || pendingCalls.isEmpty || !allowTools) {
        if (buf.isNotEmpty) {
          _client.history.add(ModelMessage.model(buf.toString()));
        }
        return;
      }

      final firstCall = pendingCalls.first;
      final firstTool = toolByName[firstCall.name];
      final status =
          firstTool?.statusLabel(firstCall.parsedArguments()) ??
          'Checking live data…';
      _set(_state.value.copyWith(isWaiting: true, statusMessage: status));

      final results = await Future.wait([
        for (final call in pendingCalls)
          _runToolCall(call, toolByName[call.name]),
      ]);
      if (_isDisposed) return;
      rounds.add(ModelToolRound(calls: pendingCalls, results: results));
      _set(
        _state.value.copyWith(
          isWaiting: true,
          statusMessage: 'Designing your view…',
        ),
      );
      buf.clear();
    }
  }

  Future<ModelToolResult> _runToolCall(
    ModelToolCall call,
    GenUiTool? tool,
  ) async {
    if (tool == null) {
      return ModelToolResult(
        toolCallId: call.id,
        name: call.name,
        content: jsonEncode({
          'status': 'unavailable',
          'reason': 'Unknown tool: ${call.name}',
        }),
      );
    }
    try {
      final result = await tool
          .execute(call.parsedArguments())
          .timeout(toolTimeout);
      return ModelToolResult(
        toolCallId: call.id,
        name: call.name,
        content: jsonEncode(result),
      );
    } on Object catch (e) {
      return ModelToolResult(
        toolCallId: call.id,
        name: call.name,
        content: jsonEncode({'status': 'unavailable', 'reason': '$e'}),
      );
    }
  }

  String _remapForCreate(
    String id,
    Set<String> before,
    Map<String, String> remapped,
  ) {
    if (!before.contains(id)) return id;
    return remapped.putIfAbsent(id, () {
      String next;
      do {
        next = '${id}__${++_surfaceEpoch}';
      } while (before.contains(next) || _ctrl.activeSurfaceIds.contains(next));
      return next;
    });
  }

  A2uiMessage? _mapMessage(
    A2uiMessage msg,
    Set<String> before,
    Set<String> createdInBatch,
    Map<String, String> remapped,
  ) {
    if (msg is DeleteSurface) return null;
    String resolve(String id) => createdInBatch.contains(id)
        ? _remapForCreate(id, before, remapped)
        : id;
    return switch (msg) {
      CreateSurface(
        :final surfaceId,
        :final catalogId,
        :final theme,
        :final sendDataModel,
      ) =>
        CreateSurface(
          surfaceId: _remapForCreate(surfaceId, before, remapped),
          catalogId: catalogId,
          theme: theme,
          sendDataModel: sendDataModel,
        ),
      UpdateComponents(:final surfaceId, :final components) => UpdateComponents(
        surfaceId: resolve(surfaceId),
        components: components,
      ),
      UpdateDataModel(:final surfaceId, :final path, :final value) =>
        UpdateDataModel(
          surfaceId: resolve(surfaceId),
          path: path,
          value: value,
        ),
      DeleteSurface() => null,
    };
  }

  bool _applyIncremental(
    List<A2uiMessage> messages,
    Set<String> before,
    Map<String, String> remapped,
    Set<String> touched,
  ) {
    final createdIds = {
      ...remapped.keys,
      for (final m in messages.whereType<CreateSurface>()) m.surfaceId,
    };
    _suppressUpdates = true;
    try {
      for (final msg in messages) {
        final mapped = _mapMessage(msg, before, createdIds, remapped);
        if (mapped == null) continue;
        touched.add(_surfaceIdOf(mapped));
        _ctrl.handleMessage(mapped);
      }
    } finally {
      _suppressUpdates = false;
    }
    for (final id in touched) {
      final def = _ctrl.registry.getSurface(id);
      if (def != null && def.components.containsKey('root')) return true;
    }
    return false;
  }

  _Attempt _apply(String raw, {Set<String> before = const {}, Object? err}) {
    final parsed = parseA2uiResponse(raw);
    final touched = <String>{};
    final remapped = <String, String>{};
    // Only remap surfaceIds that collide on a brand-new `createSurface`.
    // Pure `updateComponents` / `updateDataModel` targeting an existing
    // surfaceId are intentional in-place patches.
    final createdInBatch = {
      for (final m in parsed.messages.whereType<CreateSurface>()) m.surfaceId,
    };

    _suppressUpdates = true;
    try {
      for (final msg in parsed.messages) {
        final mapped = _mapMessage(msg, before, createdInBatch, remapped);
        if (mapped == null) continue;
        touched.add(_surfaceIdOf(mapped));
        _ctrl.handleMessage(mapped);
      }
    } finally {
      _suppressUpdates = false;
    }
    var root = false;
    String? val;
    for (final id in touched) {
      if (_ctrl.registry.getSurface(id) case final def?) {
        if (def.components.containsKey('root')) root = true;
        try {
          def.validate(_catalog.definition);
        } on A2uiValidationException catch (e) {
          val ??= e.message;
        }
      }
    }
    return (
      created: touched.difference(before).toList(),
      touched: touched,
      root: root,
      val: val,
      parse: parsed.firstError,
      err: err,
      text: parsed.text.trim(),
    );
  }

  static String _surfaceIdOf(A2uiMessage msg) => switch (msg) {
    CreateSurface(:final surfaceId) ||
    UpdateComponents(:final surfaceId) ||
    UpdateDataModel(:final surfaceId) ||
    DeleteSurface(:final surfaceId) => surfaceId,
  };

  String _retryPrompt(String prompt, _Attempt a) {
    final trunc = a.err is ModelResponseTruncatedException;
    if (a.err != null && !trunc) return prompt;
    final detail = [
      if (a.val != null) ' Validation error: ${a.val}.',
      if (trunc)
        ' The previous response was cut off; keep this one much shorter.',
    ].join();
    return '$prompt\n\n'
        'IMPORTANT: Your previous reply was not valid A2UI and was discarded.'
        '$detail Reply with exactly one fenced json code block containing a '
        'single JSON array: either createSurface (new unique surfaceId) + '
        'updateComponents with id "root", or updateComponents / '
        'updateDataModel patching the active surface. No text outside the code '
        'block.';
  }

  GenUiTurnError _errorFor(_Attempt a) => switch (a.err) {
    final ModelConfigurationException e => .new(
      kind: .config,
      message: e.message,
    ),
    TimeoutException() => const .new(
      kind: .timeout,
      message: 'The request timed out before a result arrived.',
    ),
    ModelResponseTruncatedException() => const .new(
      kind: .invalidResponse,
      message: 'The response was cut off before it finished.',
    ),
    final Object e => .new(kind: .api, message: '$e'),
    null => .new(
      kind: .invalidResponse,
      message: a.val != null
          ? 'The generated cards were invalid: ${a.val}'
          : a.parse != null
          ? 'The response contained malformed A2UI JSON.'
          : a.text.isNotEmpty
          ? 'The model answered in text instead of cards.'
          : 'The model returned an empty response.',
    ),
  };

  void _onControllerSubmit(ChatMessage msg) {
    if (_isDisposed) return;
    for (final p in msg.parts.uiInteractionParts) {
      try {
        if (jsonDecode(p.interaction) case {'error': _}) {
          debugPrint('GenUI validation report dropped: ${msg.parts}');
          return;
        }
      } on FormatException {
        // Non-JSON interaction payload proceeds as normal.
      }
    }
    _send(msg);
  }

  static String _promptFor(
    ChatMessage msg,
    DateTime now,
    String? ctxText, {
    String? activeSurfaceHint,
  }) {
    final t = msg.text.trim();
    final req = t.isNotEmpty
        ? t
        : msg.parts.uiInteractionParts.map((p) => p.interaction).join('\n');
    final c = ctxText?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    final ctx = c.isEmpty
        ? ''
        : ' Context: ${RegExp(r'[.!?]$').hasMatch(c) ? c : '$c.'}';
    final base = 'Current time is ${formatClock24(now)}.$ctx Request: $req';
    return activeSurfaceHint == null ? base : '$base\n$activeSurfaceHint';
  }
}
