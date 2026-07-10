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
    String? baseUrl,
    String? model,
    InceptionReasoningEffort? reasoningEffort,
    bool omitReasoningEffort = false,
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
       _baseUrl = baseUrl ?? _defaultBaseUrl,
       _model = model ?? _defaultModel,
       _reasoningEffort = omitReasoningEffort
           ? null
           : reasoningEffort ?? _defaultReasoningEffort,
       _temperature = temperature ?? _defaultTemperature,
       _maxTokens = maxTokens ?? _defaultMaxTokens,
       _apiKey = apiKey ?? _defaultApiKey,
       _httpClient = httpClient ?? http.Client(),
       _connectTimeout = connectTimeout ?? _defaultConnectTimeout,
       _idleTimeout = idleTimeout ?? _defaultIdleTimeout;

  static const String _defaultBaseUrl = String.fromEnvironment(
    'BAYHOP_MODEL_BASE_URL',
    defaultValue: 'https://api.inceptionlabs.ai/v1',
  );
  static const String _defaultModel = String.fromEnvironment(
    'BAYHOP_MODEL_ID',
    defaultValue: 'mercury-2',
  );
  static const String _reasoningEffortEnvironmentValue = String.fromEnvironment(
    'BAYHOP_MODEL_REASONING_EFFORT',
    defaultValue: 'medium',
  );
  static const String _temperatureEnvironmentValue = String.fromEnvironment(
    'BAYHOP_MODEL_TEMPERATURE',
    defaultValue: '0.75',
  );
  static const String _maxTokensEnvironmentValue = String.fromEnvironment(
    'BAYHOP_MODEL_MAX_TOKENS',
    defaultValue: '8192',
  );
  static final InceptionReasoningEffort? _defaultReasoningEffort =
      parseReasoningEffort(_reasoningEffortEnvironmentValue);
  static final double _defaultTemperature = parseTemperature(
    _temperatureEnvironmentValue,
  );
  static final int _defaultMaxTokens = parseMaxTokens(
    _maxTokensEnvironmentValue,
  );
  static const Duration _defaultConnectTimeout = Duration(seconds: 12);
  static const Duration _defaultIdleTimeout = Duration(seconds: 20);

  // API key supplied at build time via
  // `flutter run --dart-define=INCEPTION_API_KEY=...`.
  static const String _defaultApiKey = String.fromEnvironment(
    'INCEPTION_API_KEY',
  );

  final String _baseUrl;
  final String _model;
  final InceptionReasoningEffort? _reasoningEffort;
  final double _temperature;
  final int _maxTokens;
  final String _apiKey;
  final http.Client _httpClient;
  final Duration _connectTimeout;
  final Duration _idleTimeout;

  /// Caps how many trailing history messages are serialized per request
  /// (≈ 6 turns). GenUiSession may prune history from 49+ to 24 messages at a
  /// turn boundary; that remains above this window, so requests are unchanged.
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
            if (_reasoningEffort != null)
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

  /// Parses a model temperature, falling back to the Mercury 2 default.
  @visibleForTesting
  static double parseTemperature(String value) =>
      double.tryParse(value) ?? 0.75;

  /// Parses a maximum token count, falling back to the Mercury 2 default.
  @visibleForTesting
  static int parseMaxTokens(String value) => int.tryParse(value) ?? 8192;

  /// Parses a reasoning effort, with `none` indicating field omission.
  @visibleForTesting
  static InceptionReasoningEffort? parseReasoningEffort(String value) {
    if (value == 'none') return null;

    for (final effort in InceptionReasoningEffort.values) {
      if (effort.value == value) return effort;
    }
    return InceptionReasoningEffort.medium;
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

class InceptionConfigurationException implements ModelConfigurationException {
  const InceptionConfigurationException(this.message);

  @override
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
