import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/catalog.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

/// Locks the prompt ↔ parser contract.
///
/// The original "GenUI sometimes renders nothing" bug came from few-shot
/// examples the parser could not decode (two JSON objects in one fence). These
/// tests parse every fenced example in every prompt the app ships — including
/// the assembled system prompts — and fail if any example stops producing a
/// renderable createSurface + updateComponents pair.
void main() {
  final fenceRegExp = RegExp(r'```json\s*([\s\S]*?)\s*```');

  group('prompt examples parse into renderable surfaces', () {
    final prompts = <String, String>{
      'transit domain prompt': systemPrompt,
      'explore domain prompt': exploreSystemPrompt,
      'assembled transit system prompt': buildGenUiSystemPrompt(
        catalog: buildCatalog(),
        appPrompt: systemPrompt,
      ),
      'assembled explore system prompt': buildGenUiSystemPrompt(
        catalog: buildExploreCatalog(),
        appPrompt: exploreSystemPrompt,
      ),
    };

    for (final entry in prompts.entries) {
      test(entry.key, () {
        final fences = fenceRegExp
            .allMatches(entry.value)
            .map((match) => match.group(0)!)
            .toList();
        expect(
          fences,
          isNotEmpty,
          reason: 'Expected at least one ```json example in ${entry.key}.',
        );

        for (final fence in fences) {
          final parsed = parseA2uiResponse(fence);
          expect(
            parsed.firstError,
            isNull,
            reason:
                'Example in ${entry.key} contains an invalid A2UI '
                'message: ${parsed.firstError}',
          );
          expect(
            parsed.text.trim(),
            isEmpty,
            reason:
                'Example in ${entry.key} contains content the parser '
                'demotes to text: "${parsed.text}"',
          );

          final creates = parsed.messages.whereType<CreateSurface>().toList();
          final updates = parsed.messages
              .whereType<UpdateComponents>()
              .toList();
          expect(
            creates,
            hasLength(1),
            reason:
                'Example in ${entry.key} must contain exactly one '
                'createSurface.',
          );
          expect(
            creates.single.catalogId,
            basicCatalogId,
            reason: 'Example in ${entry.key} must use the basic catalog id.',
          );
          expect(
            updates,
            hasLength(1),
            reason:
                'Example in ${entry.key} must contain exactly one '
                'updateComponents.',
          );
          expect(
            updates.single.components.map((component) => component.id),
            contains('root'),
            reason:
                'Example in ${entry.key} must include a component with '
                'id "root".',
          );
        }
      });
    }
  });

  group('prompt examples validate against their catalog schema', () {
    test('transit few-shot example', () {
      _expectExampleValidates(systemPrompt, buildCatalog());
    });

    test('explore few-shot example', () {
      _expectExampleValidates(exploreSystemPrompt, buildExploreCatalog());
    });
  });

  group('parseA2uiResponse', () {
    test('parses one fenced JSON array of messages', () {
      final parsed = parseA2uiResponse(_arrayFence);
      expect(parsed.messages, hasLength(2));
      expect(parsed.messages.first, isA<CreateSurface>());
      expect(parsed.messages.last, isA<UpdateComponents>());
      expect(parsed.text.trim(), isEmpty);
      expect(parsed.firstError, isNull);
    });

    test('parses per-message fences', () {
      final parsed = parseA2uiResponse('''
```json
{"version":"v0.9","createSurface":{"surfaceId":"s1","catalogId":"$basicCatalogId"}}
```
```json
{"version":"v0.9","updateComponents":{"surfaceId":"s1","components":[{"id":"root","component":"Text","text":"hi"}]}}
```
''');
      expect(parsed.messages, hasLength(2));
      expect(parsed.firstError, isNull);
    });

    test('parses bare JSONL messages', () {
      final parsed = parseA2uiResponse(
        '{"version":"v0.9","createSurface":{"surfaceId":"s1",'
        '"catalogId":"$basicCatalogId"}}\n'
        '{"version":"v0.9","updateComponents":{"surfaceId":"s1",'
        '"components":[{"id":"root","component":"Text","text":"hi"}]}}',
      );
      expect(parsed.messages, hasLength(2));
      expect(parsed.text.trim(), isEmpty);
    });

    test('a truncated fence yields no messages and keeps the text', () {
      final parsed = parseA2uiResponse(
        '```json\n[{"version":"v0.9","createSurface":{"surfaceId":"s1"',
      );
      expect(parsed.messages, isEmpty);
      expect(parsed.text, isNotEmpty);
    });

    test('prose is preserved as text', () {
      final parsed = parseA2uiResponse('Take the Red Line, it is direct.');
      expect(parsed.messages, isEmpty);
      expect(parsed.text, 'Take the Red Line, it is direct.');
    });

    test('an invalid message version surfaces as firstError', () {
      final parsed = parseA2uiResponse(
        '```json\n'
        '[{"version":"v0.1","createSurface":{"surfaceId":"s1",'
        '"catalogId":"$basicCatalogId"}}]\n'
        '```',
      );
      expect(parsed.messages, isEmpty);
      expect(parsed.firstError, isA<A2uiValidationException>());
    });
  });
}

void _expectExampleValidates(String prompt, Catalog catalog) {
  final fence = RegExp(r'```json\s*([\s\S]*?)\s*```').firstMatch(prompt);
  expect(fence, isNotNull, reason: 'Prompt must contain a fenced example.');

  final parsed = parseA2uiResponse(fence!.group(0)!);
  final update = parsed.messages.whereType<UpdateComponents>().single;
  final definition = SurfaceDefinition(
    surfaceId: 'example',
    components: {
      for (final component in update.components) component.id: component,
    },
  );

  expect(
    () => definition.validate(catalog.definition),
    returnsNormally,
    reason:
        'The few-shot example must validate against the catalog schema, '
        'or real responses that imitate it will fail validation.',
  );
}

const _arrayFence =
    '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"s1","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"s1","components":[{"id":"root","component":"Text","text":"ok"}]}}
]
```
''';
