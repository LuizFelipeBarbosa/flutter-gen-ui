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

abstract class ModelClient {
  ModelClient({required this.systemPrompt});

  final List<ModelMessage> history = [];
  final String systemPrompt;
  final ValueNotifier<String> latestResponse = ValueNotifier('');
  bool _isDisposed = false;

  Stream<String> sendMessage(String text) async* {
    history.add(ModelMessage.user(text));
    if (!_isDisposed) latestResponse.value = '';

    final buffer = StringBuffer();
    try {
      await for (final chunk in generateResponse()) {
        buffer.write(chunk);
        if (!_isDisposed) latestResponse.value = buffer.toString();
        yield chunk;
      }
    } finally {
      if (buffer.isNotEmpty) history.add(ModelMessage.model(buffer.toString()));
    }
  }

  @protected
  Stream<String> generateResponse();

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    latestResponse.dispose();
  }
}
