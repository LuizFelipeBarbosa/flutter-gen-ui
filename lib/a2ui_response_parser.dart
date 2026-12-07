import 'dart:convert';

import 'package:genui/genui.dart';

class A2uiParseResult {
  const A2uiParseResult({
    required this.messages,
    required this.text,
    required this.firstError,
  });

  final List<A2uiMessage> messages;
  final String text;
  final Object? firstError;
}

final _fenceOpen = RegExp(
  r'```(?:json)?[ \t]*(?:\r?\n|\s+)',
  caseSensitive: false,
);
final _fenceLineClose = RegExp(r'(?:^|\r?\n)[ \t]*```[ \t]*(?=\r?\n|$)');

/// Synchronously extracts A2UI messages from a complete model response.
/// Handles fenced ```json blocks (arrays or objects) and bare JSON objects/arrays.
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
      final Map<String, Object?> m => [m],
      final List<Object?> l => l.whereType<Map<String, Object?>>(),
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
        emitText(jsonEncode(map));
      }
    }
  }

  var buffer = response;
  while (buffer.isNotEmpty) {
    final openMatch = _fenceOpen.firstMatch(buffer);
    if (openMatch != null) {
      final afterOpen = buffer.substring(openMatch.end);
      final lineClose = _fenceLineClose.firstMatch(afterOpen);
      final closeStart = lineClose?.start ?? afterOpen.indexOf('```');
      if (closeStart != -1) {
        final closeEnd = lineClose?.end ?? (closeStart + 3);
        emitText(buffer.substring(0, openMatch.start));
        final inner = afterOpen.substring(0, closeStart).trim();
        final fullFence = buffer.substring(
          openMatch.start,
          openMatch.end + closeEnd,
        );
        try {
          emitJson(jsonDecode(inner), fullFence);
        } on FormatException {
          emitText(fullFence);
        }
        buffer = afterOpen.substring(closeEnd);
        continue;
      }
    }

    final braceStart = buffer.indexOf('{');
    final bracketStart = buffer.indexOf('[');
    final jsonStart = switch ((braceStart, bracketStart)) {
      (-1, -1) => -1,
      (-1, final b) => b,
      (final a, -1) => a,
      (final a, final b) => a < b ? a : b,
    };
    if (jsonStart == -1) {
      emitText(buffer);
      break;
    }

    emitText(buffer.substring(0, jsonStart));
    buffer = buffer.substring(jsonStart);

    final balancedEnd = _balancedJsonEnd(buffer);
    if (balancedEnd == null) {
      if (buffer[0] == '[') {
        emitText('[');
        buffer = buffer.substring(1);
        continue;
      }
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

int? _balancedJsonEnd(String input) {
  final open = input[0];
  final close = open == '{' ? '}' : ']';
  var balance = 0;
  var inString = false;
  var escaped = false;

  for (var i = 0; i < input.length; i++) {
    final ch = input[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (inString) {
      if (ch == r'\') {
        escaped = true;
      } else if (ch == '"') {
        inString = false;
      }
      continue;
    }
    if (ch == '"') {
      inString = true;
    } else if (ch == open) {
      balance++;
    } else if (ch == close) {
      balance--;
      if (balance == 0) return i + 1;
    }
  }
  return null;
}
