import 'package:flutter/foundation.dart';

/// Thrown when a [ModelClient] cannot run because required configuration is
/// missing or invalid. This is not transient, so retrying cannot fix it.
abstract interface class ModelConfigurationException implements Exception {
  String get message;
}

/// The author of a single conversation turn.
enum MessageRole { user, model }

/// Thrown when the model hit its token limit before completing a response.
///
/// A truncated A2UI response is unusable (the JSON never balances), so the
/// session counts it as a failed attempt and retries with a shorter budget.
class ModelResponseTruncatedException implements Exception {
  const ModelResponseTruncatedException([
    this.message = 'The model response was cut off before it finished.',
  ]);

  final String message;

  @override
  String toString() => 'ModelResponseTruncatedException: $message';
}

/// One turn of conversation history, independent of any model SDK.
class ModelMessage {
  const ModelMessage.user(this.text) : role = MessageRole.user;
  const ModelMessage.model(this.text) : role = MessageRole.model;

  final MessageRole role;
  final String text;
}

/// Talks to a generative model and streams its responses.
///
/// This base class owns the bookkeeping shared by every implementation: it
/// records each conversation turn in [history] and drives [latestResponse] as a
/// response streams in. Subclasses only implement [generateResponse], which
/// knows how to call a specific model SDK and stream back its raw text chunks.
abstract class ModelClient {
  ModelClient({required this.systemPrompt});

  /// The running conversation history sent to the model on each turn.
  final List<ModelMessage> history = [];

  /// The original system prompt for guiding the interaction and teaching the
  /// model how to produce valid A2UI JSON.
  final String systemPrompt;

  /// The raw text of the most recent (or in-progress) model turn.
  ///
  /// For GenUI this is the raw A2UI JSON the model produced to drive the
  /// rendering. It updates live as the response streams in, so the UI can
  /// display the source alongside the rendered surface.
  final ValueNotifier<String> latestResponse = ValueNotifier('');

  /// Sends [text] as the user's turn and streams the model's response chunks.
  ///
  /// Records the user turn before calling the model and the model turn once
  /// the stream ends — even when it ends in an error, so any surfaces a
  /// partial response managed to create stay explained in the context sent on
  /// later turns. The session rolls both entries back itself when it discards
  /// an attempt. Subclasses don't touch [history] or [latestResponse]; they
  /// only produce chunks in [generateResponse].
  Stream<String> sendMessage(String text) async* {
    // Record the user's turn so the model has the full conversation context.
    history.add(ModelMessage.user(text));

    // Clear the previous turn's source so the panel reflects this turn only.
    latestResponse.value = '';

    final responseBuffer = StringBuffer();
    try {
      await for (final chunk in generateResponse()) {
        responseBuffer.write(chunk);
        // Expose the raw A2UI JSON live so the UI can render it as it streams.
        latestResponse.value = responseBuffer.toString();
        yield chunk;
      }
    } finally {
      // Persist the model turn so later requests know which surfaces exist.
      if (responseBuffer.isNotEmpty) {
        history.add(ModelMessage.model(responseBuffer.toString()));
      }
    }
  }

  /// Streams the raw text chunks of the model's response to the current
  /// [history].
  ///
  /// Implementations send [history] to their model SDK and yield each chunk as
  /// it arrives. History and [latestResponse] are managed by [sendMessage], so
  /// implementations should not modify them.
  @protected
  Stream<String> generateResponse();

  /// Releases any resources held by the client.
  void dispose();
}
