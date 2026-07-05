import 'dart:convert';

import 'package:genui/genui.dart';

/// What [parseA2uiResponse] extracted from a complete model response.
class A2uiParseResult {
  const A2uiParseResult({
    required this.messages,
    required this.text,
    required this.firstError,
  });

  /// The A2UI messages found, in response order.
  final List<A2uiMessage> messages;

  /// Everything that was not a valid A2UI message, in response order
  /// (prose, malformed fences, truncated JSON).
  final String text;

  /// The first message-envelope validation failure, if any block decoded as
  /// JSON but was not a valid A2UI message.
  final Object? firstError;
}

final RegExp _fence = RegExp(r'```(?:json)?\s*([\s\S]*?)\s*```');

/// Synchronously extracts A2UI messages from a complete model response.
///
/// This mirrors the genui `A2uiParserTransformer` semantics for a finished
/// response — fenced ```json blocks first (a fenced JSON array yields each
/// element as its own message), then bare balanced JSON objects, with
/// everything else collected as text — but runs as a plain function. The
/// session buffers the full response before rendering anyway (the UI shows a
/// skeleton until the turn completes), so parsing the complete text trades
/// nothing away and removes every stream-lifecycle failure mode: no shared
/// parser buffer between turns, no swallowed error events, no waiting on
/// stream `done` delivery.
A2uiParseResult parseA2uiResponse(String response) {
  final messages = <A2uiMessage>[];
  final text = StringBuffer();
  Object? firstError;

  void emitText(String value) {
    final clean = value
        .replaceAll('<a2ui_message>', '')
        .replaceAll('</a2ui_message>', '');
    if (clean.trim().isNotEmpty) text.write(clean);
  }

  void emitJson(Object? decoded, String original) {
    final maps = switch (decoded) {
      final Map<String, Object?> map => [map],
      final List<Object?> list => list.whereType<Map<String, Object?>>(),
      _ => const <Map<String, Object?>>[],
    };
    if (maps.isEmpty) {
      emitText(original);
      return;
    }
    for (final map in maps) {
      try {
        messages.add(A2uiMessage.fromJson(map));
      } on A2uiValidationException catch (error) {
        firstError ??= error;
      } on Object {
        // Not an A2UI envelope at all; keep it visible as text.
        emitText(jsonEncode(map));
      }
    }
  }

  var buffer = response;
  while (buffer.isNotEmpty) {
    final fenceMatch = _fence.firstMatch(buffer);
    if (fenceMatch != null) {
      emitText(buffer.substring(0, fenceMatch.start));
      try {
        emitJson(jsonDecode(fenceMatch.group(1) ?? ''), fenceMatch.group(0)!);
      } on FormatException {
        emitText(fenceMatch.group(0)!);
      }
      buffer = buffer.substring(fenceMatch.end);
      continue;
    }

    final braceStart = buffer.indexOf('{');
    if (braceStart == -1) {
      emitText(buffer);
      break;
    }

    emitText(buffer.substring(0, braceStart));
    buffer = buffer.substring(braceStart);

    final balancedEnd = _balancedJsonEnd(buffer);
    if (balancedEnd == null) {
      // Truncated or unbalanced JSON at the tail of the response.
      emitText(buffer);
      break;
    }

    final block = buffer.substring(0, balancedEnd);
    try {
      emitJson(jsonDecode(block), block);
    } on FormatException {
      emitText(block);
    }
    buffer = buffer.substring(balancedEnd);
  }

  return A2uiParseResult(
    messages: messages,
    text: text.toString(),
    firstError: firstError,
  );
}

/// Returns the end index (exclusive) of the balanced JSON object starting at
/// index 0 of [input], or null if it never closes.
int? _balancedJsonEnd(String input) {
  var balance = 0;
  var inString = false;
  var isEscaped = false;

  for (var i = 0; i < input.length; i++) {
    final char = input[i];

    if (isEscaped) {
      isEscaped = false;
      continue;
    }
    if (char == r'\') {
      isEscaped = true;
      continue;
    }
    if (char == '"') {
      inString = !inString;
      continue;
    }

    if (!inString) {
      if (char == '{') {
        balance++;
      } else if (char == '}') {
        balance--;
        if (balance == 0) return i + 1;
      }
    }
  }
  return null;
}
