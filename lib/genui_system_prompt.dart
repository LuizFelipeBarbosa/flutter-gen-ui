import 'package:genui/genui.dart';

const String bayhopCatalogRules = '''
REQUIRED PROPERTIES: include ALL required properties for every component.
- 'Text' requires 'text'.
- 'Image' requires 'url'.
- 'Button' requires 'action'.
- 'TextField', 'CheckBox', and other inputs require 'label'.

Component rules:
- Exactly one component in updateComponents MUST have id "root", or nothing renders.
- Never nest components inside createSurface; all content goes in updateComponents.
- Every id referenced in a children list must match a component id in the same components list.
''';

const String _sectionSeparator = '\n-------------------------------------\n\n';

String buildGenUiSystemPrompt({
  required Catalog catalog,
  required String appPrompt,
}) {
  final catalogId = catalog.catalogId ?? basicCatalogId;
  final schema = A2uiMessage.a2uiMessageSchema(catalog).toJson(indent: '  ');

  final protocol =
      '''
A2UI PROTOCOL:
Control the UI by emitting A2UI JSON messages (exactly two types):
- createSurface: opens a new surface with a NEW unique "surfaceId" ("s1", "s2", ...), "catalogId": "$catalogId", and "sendDataModel": true.
- updateComponents: fills that surface with the same "surfaceId" and a "components" list containing exactly one component with id "root".

Never update or delete prior surfaces; every response creates a fresh surface. You cannot run code or tools for UI generation; the fenced JSON block below is your only way to render UI. Do all calculations yourself.''';

  final outputFormat =
      '''
OUTPUT FORMAT (follow exactly):
Reply with a single fenced json code block containing one JSON array of two A2UI messages (createSurface then updateComponents), and nothing else — no prose or text outside the fence. Prefer specialized catalog components over plain Text:

```json
[
  {"version": "v0.9", "createSurface": {"surfaceId": "s1", "catalogId": "$catalogId", "sendDataModel": true}},
  {"version": "v0.9", "updateComponents": {"surfaceId": "s1", "components": [
    {"id": "root", "component": "Column", "align": "stretch", "children": ["intro"]},
    {"id": "intro", "component": "Text", "text": "Short answer here."}
  ]}}
]
```

Hard rules:
- One fenced json block per response containing one JSON array (createSurface then updateComponents with id "root").
- Strict JSON only: double quotes, no comments, no trailing commas, no placeholders.
- Keep responses compact (at most 8 components with short strings) so output never truncates.''';

  return [
    appPrompt,
    protocol,
    outputFormat,
    ...catalog.systemPromptFragments,
    '-----A2UI_JSON_SCHEMA_START-----\n$schema\n-----A2UI_JSON_SCHEMA_END-----',
  ].map((s) => '${s.trim()}\n').join(_sectionSeparator);
}
