import 'dart:async';
import 'dart:convert';

import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/model/streaming_http_client.dart';
import 'package:bayhop/util/http_json.dart';
import 'package:bayhop/util/json.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _envUrl = String.fromEnvironment('BAYHOP_MODEL_BASE_URL');
const _envModel = String.fromEnvironment('BAYHOP_MODEL_ID');
const _envKey = String.fromEnvironment('INCEPTION_API_KEY');
const _envEffort = String.fromEnvironment('BAYHOP_MODEL_REASONING_EFFORT');
const _envTemp = String.fromEnvironment('BAYHOP_MODEL_TEMPERATURE');
const _envMaxTok = String.fromEnvironment('BAYHOP_MODEL_MAX_TOKENS');

const String defaultInceptionModelId = 'mercury-3';

enum InceptionReasoningEffort {
  instant,
  low,
  medium,
  high;

  String get value => name;
}

class InceptionModelClient extends ModelClient {
  InceptionModelClient({
    required super.systemPrompt,
    this._apiKey,
    this._baseUrl,
    this._model,
    this._reasoningEffort,
    this._omitReasoningEffort = false,
    this._temperature,
    this._maxTokens,
    http.Client? httpClient,
    this._connectTimeout,
    this._idleTimeout,
    this.historyWindowMaxMessages = 12,
  }) : assert(historyWindowMaxMessages > 0, 'Must be positive'),
       _http = httpClient ?? createStreamingHttpClient(),
       _ownsHttp = httpClient == null;

  final String? _apiKey;
  final String? _baseUrl;
  final String? _model;
  final InceptionReasoningEffort? _reasoningEffort;
  final bool _omitReasoningEffort;
  final double? _temperature;
  final int? _maxTokens;
  final http.Client _http;
  final bool _ownsHttp;
  final Duration? _connectTimeout;
  final Duration? _idleTimeout;
  final int historyWindowMaxMessages;

  @override
  Stream<String> generateResponse() async* {
    await for (final event in generateTurn()) {
      if (event case ModelTextDelta(:final text)) yield text;
    }
  }

  @override
  Stream<ModelStreamEvent> generateTurn({
    List<ModelToolDefinition> tools = const [],
    List<ModelToolRound> toolRounds = const [],
  }) async* {
    final key = (_apiKey ?? _envKey).trim();
    if (key.isEmpty) {
      throw const InceptionConfigurationException(
        'Missing INCEPTION_API_KEY. Run Flutter with '
        '--dart-define-from-file=.env or '
        '--dart-define=INCEPTION_API_KEY=your_key_here.',
      );
    }
    final url =
        _baseUrl ??
        (_envUrl.isEmpty ? 'https://api.inceptionlabs.ai/v1' : _envUrl);
    final effort = _omitReasoningEffort
        ? null
        : _reasoningEffort ?? parseReasoningEffort(_envEffort);
    final c = _connectTimeout ?? const Duration(seconds: 12);
    final id = _idleTimeout ?? const Duration(seconds: 20);
    final msgs = <Map<String, Object?>>[
      {'role': 'system', 'content': systemPrompt},
      for (final m in windowedHistory(history, historyWindowMaxMessages))
        {'role': m.role == .user ? 'user' : 'assistant', 'content': m.text},
      for (final round in toolRounds) ...[
        {
          'role': 'assistant',
          'content': null,
          'tool_calls': [for (final tc in round.calls) tc.toOpenAiJson()],
        },
        for (final r in round.results) r.toOpenAiJson(),
      ],
    ];
    final body = <String, Object?>{
      'model':
          _model ?? (_envModel.isEmpty ? defaultInceptionModelId : _envModel),
      'messages': msgs,
      'max_tokens': _maxTokens ?? parseMaxTokens(_envMaxTok),
      'reasoning_effort': ?effort?.value,
      'stream': true,
      'temperature': _temperature ?? parseTemperature(_envTemp),
      if (tools.isNotEmpty) 'tools': [for (final t in tools) t.toOpenAiJson()],
    };
    final req = http.Request('POST', resolveApiPath(url, '/chat/completions'))
      ..headers.addAll({
        'Accept': 'text/event-stream',
        'Authorization': 'Bearer $key',
        'Content-Type': 'application/json',
      })
      ..body = jsonEncode(body);
    final res = await _http
        .send(req)
        .timeout(
          c,
          onTimeout: () => throw _to('No response from Inception within', c),
        );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final b = await res.stream.bytesToString().timeout(
        id,
        onTimeout: () => '',
      );
      final rawErr = _decodeMap(b)?['error'];
      final msg = rawErr is Map
          ? nullableString(map(rawErr)['message'])
          : nullableString(rawErr);
      throw InceptionApiException(
        statusCode: res.statusCode,
        message: msg ?? (b.isEmpty ? 'Inception API request failed.' : b),
        body: b,
      );
    }
    String? finish;
    final lines = <String>[];
    final pendingTools = <int, _ToolCallAccumulator>{};
    final stream = res.stream
        .timeout(
          id,
          onTimeout: (s) => s
            ..addError(_to('The Inception stream stalled for', id))
            ..close(),
        )
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());
    await for (final line in stream) {
      if (line.isEmpty) {
        if (_flush(lines, (r) => finish = r, pendingTools) case final delta?) {
          yield ModelTextDelta(delta);
        }
      } else if (line.startsWith('data:')) {
        lines.add(line.substring(5).trimLeft());
      }
    }
    if (_flush(lines, (r) => finish = r, pendingTools) case final tail?) {
      yield ModelTextDelta(tail);
    }
    if (finish == 'length') throw const ModelResponseTruncatedException();
    if (pendingTools.isNotEmpty) {
      final indices = pendingTools.keys.toList()..sort();
      final calls = [
        for (final idx in indices) ?pendingTools[idx]!.toCall(idx),
      ];
      if (calls.isNotEmpty) yield ModelToolCallsRequested(calls);
    }
  }

  String? _flush(
    List<String> lines,
    void Function(String) onFinish,
    Map<int, _ToolCallAccumulator> pendingTools,
  ) {
    if (lines.isEmpty) return null;
    final data = lines.join('\n');
    lines.clear();
    final d = data.isEmpty || data == '[DONE]' ? null : _decodeMap(data);
    if (d == null) return null;
    if (d['error'] case final Map<Object?, Object?> err) {
      final e = map(err);
      throw InceptionApiException(
        statusCode: integer(e['code'], fallback: 500),
        message: string(e['message'], 'Inception stream error.'),
        body: data,
      );
    } else if (d['error'] case final String errText when errText.isNotEmpty) {
      throw InceptionApiException(
        statusCode: 500,
        message: errText,
        body: data,
      );
    }
    if (strictMapList(d['choices']) case [final c, ...]) {
      if (nullableString(c['finish_reason']) case final r?) onFinish(r);
      final delta = map(c['delta']);
      for (final rawCall in strictMapList(delta['tool_calls'])) {
        final idx = integer(rawCall['index']);
        final acc = pendingTools.putIfAbsent(idx, _ToolCallAccumulator.new);
        if (nullableString(rawCall['id']) case final id?) acc.id = id;
        final fn = map(rawCall['function']);
        if (nullableString(fn['name']) case final name?) acc.name.write(name);
        if (fn['arguments'] case final String args when args.isNotEmpty) {
          acc.arguments.write(args);
        }
      }
      return nullableString(delta['content']);
    }
    return null;
  }

  static TimeoutException _to(String msg, Duration d) =>
      .new('$msg ${d.inSeconds}s.', d);
  static JsonObject? _decodeMap(String s) {
    try {
      final v = jsonDecode(s);
      return v is Map ? map(v) : null;
    } on Object {
      return null;
    }
  }

  @visibleForTesting
  static List<ModelMessage> windowedHistory(List<ModelMessage> h, int max) {
    if (h.length <= max) return h;
    final i = h.indexWhere((m) => m.role != .model, h.length - max);
    return h.sublist(i < 0 ? h.length - 1 : i);
  }

  @visibleForTesting
  static double parseTemperature(String v) => double.tryParse(v) ?? 0.75;
  @visibleForTesting
  static int parseMaxTokens(String v) => int.tryParse(v) ?? 8192;
  @visibleForTesting
  static InceptionReasoningEffort? parseReasoningEffort(String v) =>
      v == 'none' ? null : .values.asNameMap()[v] ?? .medium;
  @override
  void dispose() {
    super.dispose();
    if (_ownsHttp) _http.close();
  }
}

class _ToolCallAccumulator {
  String? id;
  final StringBuffer name = StringBuffer();
  final StringBuffer arguments = StringBuffer();

  ModelToolCall? toCall(int index) {
    final n = name.toString().trim();
    if (n.isEmpty) return null;
    return ModelToolCall(
      id: (id != null && id!.isNotEmpty) ? id! : 'call_$index',
      name: n,
      arguments: arguments.toString(),
    );
  }
}

class InceptionConfigurationException implements ModelConfigurationException {
  const InceptionConfigurationException(this.message);
  @override
  final String message;
  @override
  String toString() => 'InceptionConfigurationException: $message';
}

class InceptionApiException implements ModelApiException {
  const InceptionApiException({
    required this.statusCode,
    required this.message,
    required this.body,
  });
  final int statusCode;
  final String message;
  final String body;
  @override
  bool get isRetryable =>
      statusCode == 408 || statusCode == 429 || statusCode >= 500;
  @override
  String toString() => 'InceptionApiException ($statusCode): $message';
}
