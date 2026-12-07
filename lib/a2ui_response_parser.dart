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
final _surfaceIdField = RegExp(r'"surfaceId"\s*:\s*"([^"]+)"');
final _componentsField = RegExp(r'"components"\s*:\s*\[');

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
      } on Object catch (error) {
        firstError ??= error;
      }
    }
  }

  var buffer = response;
  while (buffer.isNotEmpty) {
    final openMatch = _fenceOpen.firstMatch(buffer);
    if (openMatch != null) {
      final openTag = buffer.substring(openMatch.start, openMatch.end);
      final isJsonFence = openTag.toLowerCase().contains('json');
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
        final looksJson =
            isJsonFence || inner.startsWith('{') || inner.startsWith('[');
        try {
          emitJson(jsonDecode(inner), fullFence);
        } on FormatException catch (error) {
          if (looksJson) {
            firstError ??= error;
          } else {
            emitText(fullFence);
          }
        }
        buffer = afterOpen.substring(closeEnd);
        continue;
      }
      final trimmedAfter = afterOpen.trim();
      final looksJson =
          isJsonFence ||
          trimmedAfter.startsWith('{') ||
          trimmedAfter.startsWith('[');
      if (looksJson) {
        emitText(buffer.substring(0, openMatch.start));
        try {
          emitJson(jsonDecode(trimmedAfter), buffer.substring(openMatch.start));
        } on FormatException catch (error) {
          firstError ??= error;
        }
        break;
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
      if (_looksLikeA2uiJson(buffer)) {
        firstError ??= const FormatException('Truncated A2UI JSON.');
        break;
      }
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

bool _looksLikeA2uiJson(String s) =>
    s.contains('"createSurface"') ||
    s.contains('"updateComponents"') ||
    s.contains('"updateDataModel"') ||
    s.contains('"version"');

/// Incrementally extracts A2UI messages from a streaming model response.
///
/// Works with both multi-message JSONL streams and single-array responses:
/// emits complete top-level messages (`createSurface`, `updateComponents`,
/// `updateDataModel`) as soon as each JSON object balances, AND peeks inside
/// an in-progress `updateComponents` array to emit render-safe partial updates
/// as individual component objects finish streaming.
class IncrementalA2uiParser {
  final StringBuffer _buf = StringBuffer();
  int _cursor = 0;
  String? _lastSurfaceId;

  // Partial state while an `updateComponents` object is still streaming.
  int _partialAnchor = -1;
  int _partialCompScan = 0;
  final Map<String, Map<String, Object?>> _partialRaw = {};
  int _lastEmittedReadyCount = 0;

  List<A2uiMessage> addChunk(String chunk) {
    if (chunk.isEmpty) return const [];
    _buf.write(chunk);
    final raw = _buf.toString();
    final out = <A2uiMessage>[];

    while (_cursor < raw.length) {
      _skipDelimiters(raw);
      if (_cursor >= raw.length) break;

      if (raw[_cursor] != '{') {
        final next = raw.indexOf('{', _cursor);
        if (next == -1) break;
        _cursor = next;
      }

      final slice = raw.substring(_cursor);
      final end = _balancedJsonEnd(slice);
      if (end == null) {
        final partial = _extractPartialUpdate(slice);
        if (partial != null) out.add(partial);
        break;
      }

      final block = slice.substring(0, end);
      _cursor += end;
      _resetPartial();

      try {
        final decoded = jsonDecode(block);
        if (decoded is Map) {
          final m = <String, Object?>{
            for (final e in decoded.entries) '${e.key}': e.value,
          };
          final msg = A2uiMessage.fromJson(m);
          if (msg case CreateSurface(:final surfaceId)) {
            _lastSurfaceId = surfaceId;
          } else if (msg case UpdateComponents(:final surfaceId)) {
            _lastSurfaceId = surfaceId;
          }
          out.add(msg);
        }
      } on Object {
        // Ignore malformed incremental objects; final parse handles errors.
      }
    }

    return out;
  }

  void _skipDelimiters(String raw) {
    while (_cursor < raw.length) {
      final ch = raw[_cursor];
      if (ch == ' ' ||
          ch == '\n' ||
          ch == '\r' ||
          ch == '\t' ||
          ch == ',' ||
          ch == '[' ||
          ch == ']') {
        _cursor++;
        continue;
      }
      if (raw.startsWith('```', _cursor)) {
        final nl = raw.indexOf('\n', _cursor + 3);
        _cursor = nl == -1 ? raw.length : nl + 1;
        continue;
      }
      break;
    }
  }

  void _resetPartial() {
    _partialAnchor = -1;
    _partialCompScan = 0;
    _partialRaw.clear();
    _lastEmittedReadyCount = 0;
  }

  UpdateComponents? _extractPartialUpdate(String slice) {
    if (!slice.contains('"updateComponents"')) return null;
    final compMatch = _componentsField.firstMatch(slice);
    if (compMatch == null) return null;
    final sid = _surfaceIdField.firstMatch(slice)?.group(1) ?? _lastSurfaceId;
    if (sid == null || sid.isEmpty) return null;

    if (_partialAnchor != _cursor) {
      _partialAnchor = _cursor;
      _partialCompScan = compMatch.end;
      _partialRaw.clear();
      _lastEmittedReadyCount = 0;
    }

    var added = false;
    while (_partialCompScan < slice.length) {
      final nextBrace = slice.indexOf('{', _partialCompScan);
      if (nextBrace == -1) break;
      final compSlice = slice.substring(nextBrace);
      final compEnd = _balancedJsonEnd(compSlice);
      if (compEnd == null) break;
      _partialCompScan = nextBrace + compEnd;
      try {
        final decoded = jsonDecode(compSlice.substring(0, compEnd));
        if (decoded is Map) {
          final map = <String, Object?>{
            for (final e in decoded.entries) '${e.key}': e.value,
          };
          final id = map['id'];
          final comp = map['component'];
          if (id is String &&
              id.isNotEmpty &&
              comp is String &&
              comp.isNotEmpty) {
            _partialRaw[id] = map;
            added = true;
          }
        }
      } on Object {
        // Skip incomplete/non-component object.
      }
    }

    if (!added || !_partialRaw.containsKey('root')) return null;
    final ready = _prunePartialComponents(_partialRaw);
    if (!ready.containsKey('root') || ready.length <= _lastEmittedReadyCount) {
      return null;
    }
    final comps = <Component>[];
    for (final entry in ready.values) {
      try {
        comps.add(Component.fromJson(entry));
      } on Object {
        return null;
      }
    }
    _lastEmittedReadyCount = ready.length;
    return UpdateComponents(surfaceId: sid, components: comps);
  }

  static Map<String, Map<String, Object?>> _prunePartialComponents(
    Map<String, Map<String, Object?>> raw,
  ) {
    final ids = raw.keys.toSet();
    final pruned = <String, Map<String, Object?>>{};
    for (final e in raw.entries) {
      final copy = Map<String, Object?>.of(e.value);
      final child = copy['child'];
      if (child is String && !ids.contains(child)) continue;

      final children = copy['children'];
      if (children is List) {
        final available = [
          for (final c in children)
            if (c is String && ids.contains(c)) c,
        ];
        if (available.isEmpty) continue;
        copy['children'] = available;
      }

      final tabs = copy['tabs'];
      if (tabs is List) {
        final readyTabs = [
          for (final t in tabs)
            if (t is Map && t['child'] is String && ids.contains(t['child'])) t,
        ];
        if (readyTabs.isEmpty) continue;
        copy['tabs'] = readyTabs;
      }

      pruned[e.key] = copy;
    }

    // Second pass: ensure containers only point at IDs that survived pruning.
    final validIds = pruned.keys.toSet();
    final clean = <String, Map<String, Object?>>{};
    for (final e in pruned.entries) {
      final copy = Map<String, Object?>.of(e.value);
      final child = copy['child'];
      if (child is String && !validIds.contains(child)) continue;
      final children = copy['children'];
      if (children is List) {
        final available = [
          for (final c in children)
            if (c is String && validIds.contains(c)) c,
        ];
        if (available.isEmpty) continue;
        copy['children'] = available;
      }
      clean[e.key] = copy;
    }
    return clean;
  }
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
