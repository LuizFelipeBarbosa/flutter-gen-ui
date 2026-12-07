import 'dart:async';
import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/catalog.dart';
import 'package:bayhop/genui_system_prompt.dart';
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
    this.isDegraded = false,
    this.latestText = '',
    this.error,
  });
  final List<String> surfaces;
  final bool isWaiting;
  final bool isDegraded;
  final String latestText;
  final GenUiTurnError? error;

  GenUiSessionState copyWith({
    List<String>? surfaces,
    bool? isWaiting,
    bool? isDegraded,
    String? latestText,
    GenUiTurnError? error,
    bool clearError = false,
  }) => .new(
    surfaces: surfaces ?? this.surfaces,
    isWaiting: isWaiting ?? this.isWaiting,
    isDegraded: isDegraded ?? this.isDegraded,
    latestText: latestText ?? this.latestText,
    error: clearError ? null : (error ?? this.error),
  );
}

typedef _Attempt = ({
  List<String> created,
  bool root,
  String? val,
  Object? parse,
  Object? err,
  String text,
});

/// App-owned GenUI turn pipeline: per-turn parse, validate, rollback, retry.
class GenUiSession {
  GenUiSession({
    required ModelClient Function({required String systemPrompt})
    modelClientBuilder,
    GenUiCatalogBuilder? catalogBuilder,
    String systemPrompt = p.systemPrompt,
    this._contextProvider,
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
    final prompt = _promptFor(message, _now(), _contextProvider?.call());
    final mark = h.length;
    _Attempt? attempt;
    for (var i = 1; i <= maxAttemptsPerTurn; i++) {
      final before = Set.of(_ctrl.activeSurfaceIds);
      final buf = StringBuffer();
      Object? err;
      try {
        final p = i == 1 ? prompt : _retryPrompt(prompt, attempt!);
        await _client.sendMessage(p).forEach(buf.write);
      } on Object catch (e) {
        err = e;
      }
      if (_isDisposed) return;
      final a = attempt = _apply(buf.toString(), before: before, err: err);
      final ok =
          a.root && a.text.isEmpty && (a.err ?? a.parse ?? a.val) == null;
      if (ok || (i == maxAttemptsPerTurn && a.root)) {
        if (i > 1 && mark < h.length) h[mark] = .user(prompt);
        _pruneSurfaces(keep: a.created.toSet());
        if (!ok) {
          _degradedTurn = (historyMark: mark, created: a.created);
        }
        return _set(.new(surfaces: _ids, isDegraded: !ok));
      }
      _delete(a.created);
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

  _Attempt _apply(String raw, {Set<String> before = const {}, Object? err}) {
    final parsed = parseA2uiResponse(raw);
    final touched = <String>{};
    final remapped = <String, String>{};
    String resolveId(String id) {
      if (!before.contains(id)) return id;
      return remapped.putIfAbsent(id, () {
        String next;
        do {
          next = '${id}__${++_surfaceEpoch}';
        } while (before.contains(next) ||
            _ctrl.activeSurfaceIds.contains(next));
        return next;
      });
    }

    _suppressUpdates = true;
    try {
      for (final msg in parsed.messages) {
        if (msg is DeleteSurface) continue;
        final mapped = switch (msg) {
          CreateSurface(
            :final surfaceId,
            :final catalogId,
            :final theme,
            :final sendDataModel,
          ) =>
            CreateSurface(
              surfaceId: resolveId(surfaceId),
              catalogId: catalogId,
              theme: theme,
              sendDataModel: sendDataModel,
            ),
          UpdateComponents(:final surfaceId, :final components) =>
            UpdateComponents(
              surfaceId: resolveId(surfaceId),
              components: components,
            ),
          UpdateDataModel(:final surfaceId, :final path, :final value) =>
            UpdateDataModel(
              surfaceId: resolveId(surfaceId),
              path: path,
              value: value,
            ),
          DeleteSurface() => null,
        };
        if (mapped == null) continue;
        final sid = switch (mapped) {
          CreateSurface(:final surfaceId) ||
          UpdateComponents(:final surfaceId) ||
          UpdateDataModel(:final surfaceId) ||
          DeleteSurface(:final surfaceId) => surfaceId,
        };
        touched.add(sid);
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
      root: root,
      val: val,
      parse: parsed.firstError,
      err: err,
      text: parsed.text.trim(),
    );
  }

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
        'single JSON array: first a createSurface message with a new unique '
        'surfaceId, then an updateComponents message whose components include '
        'one with id "root". No text outside the code block.';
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

  static String _promptFor(ChatMessage msg, DateTime now, String? ctxText) {
    final t = msg.text.trim();
    final req = t.isNotEmpty
        ? t
        : msg.parts.uiInteractionParts.map((p) => p.interaction).join('\n');
    final c = ctxText?.trim().replaceAll(RegExp(r'\s+'), ' ') ?? '';
    final ctx = c.isEmpty
        ? ''
        : ' Context: ${RegExp(r'[.!?]$').hasMatch(c) ? c : '$c.'}';
    return 'Current time is ${formatClock24(now)}.$ctx Request: $req';
  }
}
