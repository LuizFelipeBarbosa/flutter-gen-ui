import 'dart:convert';

import 'package:flutter/foundation.dart';

abstract interface class ModelConfigurationException implements Exception {
  String get message;
}

abstract interface class ModelApiException implements Exception {
  bool get isRetryable;
}

enum MessageRole { user, model }

class ModelResponseTruncatedException implements Exception {
  const ModelResponseTruncatedException([
    this.message = 'The model response was cut off before it finished.',
  ]);

  final String message;

  @override
  String toString() => 'ModelResponseTruncatedException: $message';
}

class ModelMessage {
  const ModelMessage.user(this.text) : role = MessageRole.user;
  const ModelMessage.model(this.text) : role = MessageRole.model;

  final MessageRole role;
  final String text;
}

@immutable
class ModelToolDefinition {
  const ModelToolDefinition({
    required this.name,
    required this.description,
    required this.parameters,
  });

  final String name;
  final String description;
  final Map<String, Object?> parameters;

  Map<String, Object?> toOpenAiJson() => {
    'type': 'function',
    'function': {
      'name': name,
      'description': description,
      'parameters': parameters,
    },
  };
}

@immutable
class ModelToolCall {
  const ModelToolCall({
    required this.id,
    required this.name,
    required this.arguments,
  });

  final String id;
  final String name;
  final String arguments;

  Map<String, Object?> parsedArguments() {
    try {
      final decoded = jsonDecode(arguments);
      if (decoded is Map) {
        return {for (final e in decoded.entries) '${e.key}': e.value};
      }
    } on Object {
      // Fall back to empty args when the model emits invalid JSON.
    }
    return const {};
  }

  Map<String, Object?> toOpenAiJson() => {
    'id': id,
    'type': 'function',
    'function': {'name': name, 'arguments': arguments},
  };
}

@immutable
class ModelToolResult {
  const ModelToolResult({
    required this.toolCallId,
    required this.name,
    required this.content,
  });

  final String toolCallId;
  final String name;
  final String content;

  Map<String, Object?> toOpenAiJson() => {
    'role': 'tool',
    'tool_call_id': toolCallId,
    'name': name,
    'content': content,
  };
}

@immutable
class ModelToolRound {
  const ModelToolRound({required this.calls, required this.results});

  final List<ModelToolCall> calls;
  final List<ModelToolResult> results;
}

sealed class ModelStreamEvent {
  const ModelStreamEvent();
}

final class ModelTextDelta extends ModelStreamEvent {
  const ModelTextDelta(this.text);
  final String text;
}

final class ModelToolCallsRequested extends ModelStreamEvent {
  const ModelToolCallsRequested(this.calls);
  final List<ModelToolCall> calls;
}

abstract class ModelClient {
  ModelClient({required this.systemPrompt});

  final List<ModelMessage> history = [];
  final String systemPrompt;
  final ValueNotifier<String> latestResponse = ValueNotifier('');
  bool _isDisposed = false;

  Stream<String> sendMessage(String text) async* {
    await for (final event in sendTurn(text)) {
      if (event case ModelTextDelta(:final text)) yield text;
    }
  }

  Stream<ModelStreamEvent> sendTurn(
    String text, {
    List<ModelToolDefinition> tools = const [],
    List<ModelToolRound> toolRounds = const [],
    bool appendUserToHistory = true,
    bool appendModelToHistory = true,
  }) async* {
    if (appendUserToHistory) history.add(ModelMessage.user(text));
    if (!_isDisposed) latestResponse.value = '';

    final buffer = StringBuffer();
    try {
      await for (final event in generateTurn(
        tools: tools,
        toolRounds: toolRounds,
      )) {
        if (event case ModelTextDelta(:final text)) {
          buffer.write(text);
          if (!_isDisposed) latestResponse.value = buffer.toString();
        }
        yield event;
      }
    } finally {
      if (appendModelToHistory && buffer.isNotEmpty) {
        history.add(ModelMessage.model(buffer.toString()));
      }
    }
  }

  @protected
  Stream<ModelStreamEvent> generateTurn({
    List<ModelToolDefinition> tools = const [],
    List<ModelToolRound> toolRounds = const [],
  }) => generateResponse().map(ModelTextDelta.new);

  @protected
  Stream<String> generateResponse();

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    latestResponse.dispose();
  }
}
