import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/catalog.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import 'support/fakes.dart';

void main() {
  final fenceRe = RegExp(r'```json\s*([\s\S]*?)\s*```');

  group('prompt examples parse and validate', () {
    final prompts = <String, (String, Catalog?)>{
      'transit domain': (systemPrompt, buildCatalog()),
      'explore domain': (exploreSystemPrompt, buildExploreCatalog()),
      'assembled transit': (
        buildGenUiSystemPrompt(
          catalog: buildCatalog(),
          appPrompt: systemPrompt,
        ),
        null,
      ),
      'assembled explore': (
        buildGenUiSystemPrompt(
          catalog: buildExploreCatalog(),
          appPrompt: exploreSystemPrompt,
        ),
        null,
      ),
    };

    for (final MapEntry(:key, value: (prompt, catalog)) in prompts.entries) {
      test(key, () {
        final fences = fenceRe
            .allMatches(prompt)
            .map((m) => m.group(0)!)
            .toList();
        expect(fences, isNotEmpty);
        for (final fence in fences) {
          final parsed = parseA2uiResponse(fence);
          expect(parsed.firstError, isNull);
          expect(parsed.text.trim(), isEmpty);
          final creates = parsed.messages.whereType<CreateSurface>().toList();
          final updates = parsed.messages
              .whereType<UpdateComponents>()
              .toList();
          expect(creates, hasLength(1));
          expect(creates.single.catalogId, basicCatalogId);
          expect(updates, hasLength(1));
          expect(updates.single.components.map((c) => c.id), contains('root'));
          if (catalog != null) {
            final def = SurfaceDefinition(
              surfaceId: 'example',
              components: {for (final c in updates.single.components) c.id: c},
            );
            expect(() => def.validate(catalog.definition), returnsNormally);
          }
        }
      });
    }
  });

  group('parseA2uiResponse', () {
    test('parses fenced array, per-message fences, and bare JSONL', () {
      final fenced = parseA2uiResponse(validSurfaceResponse('s1'));
      expect(fenced.messages, hasLength(2));
      expect(fenced.messages.first, isA<CreateSurface>());
      expect(fenced.messages.last, isA<UpdateComponents>());
      expect(fenced.text.trim(), isEmpty);
      expect(fenced.firstError, isNull);

      final multi = parseA2uiResponse('''
```json
{"version":"v0.9","createSurface":{"surfaceId":"s1","catalogId":"$basicCatalogId"}}
```
```json
{"version":"v0.9","updateComponents":{"surfaceId":"s1","components":[{"id":"root","component":"Text","text":"hi"}]}}
```''');
      expect(multi.messages, hasLength(2));
      expect(multi.firstError, isNull);

      final jsonl = parseA2uiResponse(
        '{"version":"v0.9","createSurface":{"surfaceId":"s1",'
        '"catalogId":"$basicCatalogId"}}\n'
        '{"version":"v0.9","updateComponents":{"surfaceId":"s1",'
        '"components":[{"id":"root","component":"Text","text":"hi"}]}}',
      );
      expect(jsonl.messages, hasLength(2));
      expect(jsonl.text.trim(), isEmpty);
    });

    test('handles truncated fences, plain prose, and invalid version', () {
      final cut = parseA2uiResponse(
        '```json\n[{"version":"v0.9","createSurface":{"surfaceId":"s1"',
      );
      expect(cut.messages, isEmpty);
      expect(cut.text, isEmpty);
      expect(cut.firstError, isA<FormatException>());

      final prose = parseA2uiResponse('Take the Red Line, it is direct.');
      expect(prose.messages, isEmpty);
      expect(prose.text, 'Take the Red Line, it is direct.');

      final badVer = parseA2uiResponse(
        '```json\n[{"version":"v0.1","createSurface":{"surfaceId":"s1", '
        '"catalogId":"$basicCatalogId"}}]\n```',
      );
      expect(badVer.messages, isEmpty);
      expect(badVer.firstError, isA<A2uiValidationException>());
    });
  });
}
