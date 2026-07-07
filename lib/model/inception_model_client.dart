import 'dart:async';
import 'dart:convert';

import 'package:bayhop/model/model_client.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

enum InceptionReasoningEffort {
  instant('instant'),
  low('low'),
  medium('medium'),
  high('high');

  const InceptionReasoningEffort(this.value);

  final String value;
}

/// A [ModelClient] backed by Inception Labs' Mercury 2 chat model.
///
/// It calls Inception's OpenAI-compatible chat completions endpoint directly
/// and streams the raw text chunks so GenUI can render A2UI as it arrives.
class InceptionModelClient extends ModelClient {
  InceptionModelClient({
    required super.systemPrompt,
    String? apiKey,
    String? model,
    InceptionReasoningEffort? reasoningEffort,
    double? temperature,
    int? maxTokens,
    http.Client? httpClient,
    Duration? connectTimeout,
    Duration? idleTimeout,
    this.historyWindowMaxMessages = 12,
  }) : assert(
         historyWindowMaxMessages > 0,
         'historyWindowMaxMessages must be positive',
       ),
       _model = model ?? _defaultModel,
       _reasoningEffort = reasoningEffort ?? _defaultReasoningEffort,
       _temperature = temperature ?? _defaultTemperature,
       _maxTokens = maxTokens ?? _defaultMaxTokens,
       _apiKey = apiKey ?? _defaultApiKey,
       _httpClient = httpClient ?? http.Client(),
       _connectTimeout = connectTimeout ?? _defaultConnectTimeout,
       _idleTimeout = idleTimeout ?? _defaultIdleTimeout;

  static const String _baseUrl = 'https://api.inceptionlabs.ai/v1';
  static const String _defaultModel = 'mercury-2';
  static const InceptionReasoningEffort _defaultReasoningEffort =
      InceptionReasoningEffort.medium;
  static const double _defaultTemperature = 0.75;
  static const int _defaultMaxTokens = 8192;
  static const Duration _defaultConnectTimeout = Duration(seconds: 12);
  static const Duration _defaultIdleTimeout = Duration(seconds: 20);

  // API key supplied at build time via
  // `flutter run --dart-define=INCEPTION_API_KEY=...`.
  static const String _defaultApiKey = String.fromEnvironment(
    'INCEPTION_API_KEY',
  );

  final String _model;
  final InceptionReasoningEffort _reasoningEffort;
  final double _temperature;
  final int _maxTokens;
  final String _apiKey;
  final http.Client _httpClient;
  final Duration _connectTimeout;
  final Duration _idleTimeout;

  /// Caps how many trailing history messages are serialized per request
  /// (≈ 6 turns). The in-memory [ModelClient.history] list itself is never
  /// mutated — GenUiSession's rollback indices must stay valid.
  final int historyWindowMaxMessages;

  @override
  Stream<String> generateResponse() async* {
    final apiKey = _apiKey.trim();
    if (apiKey.isEmpty) {
      throw const InceptionConfigurationException(
        'Missing INCEPTION_API_KEY. Run Flutter with '
        '--dart-define-from-file=.env or '
        '--dart-define=INCEPTION_API_KEY=your_key_here.',
      );
    }

    final request =
        http.Request(
            'POST',
            Uri.parse('$_baseUrl/chat/completions'),
          )
          ..headers.addAll({
            'Accept': 'text/event-stream',
            'Authorization': 'Bearer $apiKey',
            'Content-Type': 'application/json',
          })
          ..body = jsonEncode({
            'model': _model,
            'messages': [
              {'role': 'system', 'content': systemPrompt},
              ...windowedHistory(
                history,
                historyWindowMaxMessages,
              ).map(_toMessageJson),
            ],
            'max_tokens': _maxTokens,
            'reasoning_effort': _reasoningEffort.value,
            'stream': true,
            'temperature': _temperature,
          });

    final response = await _httpClient
        .send(request)
        .timeout(
          _connectTimeout,
          onTimeout: () => throw TimeoutException(
            'No response from Inception within '
            '${_connectTimeout.inSeconds}s.',
            _connectTimeout,
          ),
        );
    if (response.statusCode >= 400) {
      final body = await response.stream.bytesToString();
      throw InceptionApiException(
        statusCode: response.statusCode,
        message: _errorMessageFrom(body),
        body: body,
      );
    }

    final finishReason = _FinishReasonHolder();
    // The idle timeout wraps the raw byte stream, not the delta generator: a
    // generator parked on `await for` over a silent stream cannot process
    // cancellation, so an outer timeout would deadlock instead of erroring.
    // Erroring the source completes the generator's pending await instead.
    final bytes = response.stream.timeout(
      _idleTimeout,
      onTimeout: (sink) {
        sink
          ..addError(
            TimeoutException(
              'The Inception stream stalled for '
              '${_idleTimeout.inSeconds}s.',
              _idleTimeout,
            ),
          )
          ..close();
      },
    );

    await for (final delta in _contentDeltasFrom(bytes, finishReason)) {
      yield delta;
    }

    if (finishReason.value == 'length') {
      throw const ModelResponseTruncatedException();
    }
  }

  /// Returns the trailing slice of [history] to serialize on a request.
  ///
  /// Returns [history] unchanged when it already fits within [maxMessages].
  /// Otherwise takes the last [maxMessages] entries and drops any leading
  /// model turns so the window never starts with an orphaned model message;
  /// the final entry (the just-appended user message) is always kept. Never
  /// mutates [history] itself.
  @visibleForTesting
  static List<ModelMessage> windowedHistory(
    List<ModelMessage> history,
    int maxMessages,
  ) {
    if (history.length <= maxMessages) return history;

    var start = history.length - maxMessages;
    while (start < history.length - 1 &&
        history[start].role == MessageRole.model) {
      start++;
    }
    return history.sublist(start);
  }

  Map<String, String> _toMessageJson(ModelMessage message) => {
    'role': switch (message.role) {
      MessageRole.user => 'user',
      MessageRole.model => 'assistant',
    },
    'content': message.text,
  };

  Stream<String> _contentDeltasFrom(
    Stream<List<int>> bytes,
    _FinishReasonHolder finishReason,
  ) async* {
    final dataLines = <String>[];

    await for (final line
        in bytes
            .transform(utf8.decoder)
            .transform(
              const LineSplitter(),
            )) {
      if (line.isEmpty) {
        final delta = _contentDeltaFrom(dataLines.join('\n'), finishReason);
        dataLines.clear();
        if (delta == null) continue;
        yield delta;
        continue;
      }

      if (line.startsWith('data:')) {
        dataLines.add(line.substring('data:'.length).trimLeft());
      }
    }

    if (dataLines.isNotEmpty) {
      final delta = _contentDeltaFrom(dataLines.join('\n'), finishReason);
      if (delta != null) yield delta;
    }
  }

  String? _contentDeltaFrom(String data, _FinishReasonHolder finishReason) {
    if (data.isEmpty || data == '[DONE]') return null;

    final Map<String, dynamic> decoded;
    try {
      decoded = jsonDecode(data) as Map<String, dynamic>;
    } on FormatException {
      // Skip undecodable SSE payloads instead of failing the whole stream.
      return null;
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return null;

    final firstChoice = choices.first;
    if (firstChoice is! Map<String, dynamic>) return null;

    final reason = firstChoice['finish_reason'];
    if (reason is String && reason.isNotEmpty) finishReason.value = reason;

    final delta = firstChoice['delta'];
    if (delta is! Map<String, dynamic>) return null;

    final content = delta['content'];
    if (content is! String || content.isEmpty) return null;

    return content;
  }

  String _errorMessageFrom(String body) {
    try {
      final decoded = jsonDecode(body) as Map<String, dynamic>;
      final error = decoded['error'];
      if (error is Map<String, dynamic>) {
        final message = error['message'];
        if (message is String && message.isNotEmpty) return message;
      }
    } on Object {
      // Fall through to the raw body below.
    }

    return body.isEmpty ? 'Inception API request failed.' : body;
  }

  @override
  void dispose() {
    latestResponse.dispose();
    _httpClient.close();
  }
}

class _FinishReasonHolder {
  String? value;
}

class InceptionConfigurationException implements Exception {
  const InceptionConfigurationException(this.message);

  final String message;

  @override
  String toString() => 'InceptionConfigurationException: $message';
}

class InceptionApiException implements Exception {
  const InceptionApiException({
    required this.statusCode,
    required this.message,
    required this.body,
  });

  final int statusCode;
  final String message;
  final String body;

  @override
  String toString() => 'InceptionApiException ($statusCode): $message';
}
