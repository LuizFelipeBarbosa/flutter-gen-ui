import 'package:genui/genui.dart';

/// App-owned required-property rules shared by the transit and explore
/// catalogs.
///
/// Replaces the framework's `BasicCatalogItems.basicCatalogRules`, whose
/// example embeds a `//` comment inside fenced JSON and shows a lone
/// `updateComponents` fence — both formats break the bundled A2UI parser if
/// the model imitates them. These rules are text-only; the single valid
/// example lives in [buildGenUiSystemPrompt]'s OUTPUT FORMAT section.
const String bayhopCatalogRules = '''
REQUIRED PROPERTIES: include ALL required properties for every component.
- 'Text' requires 'text'.
- 'Image' requires 'url'.
- 'Button' requires 'action'.
- 'TextField', 'CheckBox', and other inputs require 'label'.

Component rules:
- Exactly one component in updateComponents MUST have id "root", or nothing
  renders.
- Never nest components inside createSurface. createSurface only sets up the
  surface id and catalog; all content goes in updateComponents.
- Every id referenced in a children list must match a component id defined in
  the same components list.
''';

const String _sectionSeparator = '\n-------------------------------------\n\n';

/// Assembles the complete system prompt for a GenUI session.
///
/// This replaces the genui package's `PromptBuilder`, whose OUTPUT FORMAT
/// section tells the model to emit "a valid A2UI JSON object … fenced with
/// ```json". The bundled parser decodes a fenced block with a single
/// `jsonDecode`, so two messages in one fence throw and render nothing. The
/// contract pinned here is the one format the parser handles atomically:
/// exactly one ```json fence containing a JSON array of A2UI messages. A
/// truncated response then fails cleanly (unclosed fence → no surface) instead
/// of rendering a half-built card, and the session can detect it and retry.
String buildGenUiSystemPrompt({
  required Catalog catalog,
  required String appPrompt,
}) {
  final catalogId = catalog.catalogId ?? basicCatalogId;
  final schema = A2uiMessage.a2uiMessageSchema(catalog).toJson(indent: '  ');

  final protocol =
      '''
A2UI PROTOCOL:
You control the app's UI by emitting A2UI JSON messages. Exactly two message
types are supported:
- createSurface: opens a new surface. Requires "surfaceId" (a NEW unique id
  for every response: "s1" for your first response, then "s2", "s3", and so
  on), "catalogId" (always exactly "$catalogId"), and
  "sendDataModel": true.
- updateComponents: fills that surface. Requires the same "surfaceId" and a
  "components" list in which exactly one component has id "root".

Never update or delete surfaces from previous turns; every response creates a
fresh surface. You cannot execute code, use tools, or call functions for UI
generation; the fenced JSON block described below is your only way to render
UI. Do all calculations yourself.''';

  final outputFormat =
      '''
OUTPUT FORMAT (follow exactly):
Reply with a single fenced code block containing one JSON array of A2UI
messages, and nothing else — no prose, no markdown, and no text before or
after the fence. The array holds exactly two messages: first createSurface,
then updateComponents.

The envelope must look like this. Only the components differ per response —
always prefer the specialized catalog components described in this prompt over
plain Text:

```json
[
  {
    "version": "v0.9",
    "createSurface": {
      "surfaceId": "s1",
      "catalogId": "$catalogId",
      "sendDataModel": true
    }
  },
  {
    "version": "v0.9",
    "updateComponents": {
      "surfaceId": "s1",
      "components": [
        {
          "id": "root",
          "component": "Column",
          "align": "stretch",
          "children": ["intro"]
        },
        {"id": "intro", "component": "Text", "text": "Short answer here."}
      ]
    }
  }
]
```

Hard rules:
- Exactly one fenced json code block per response, containing exactly one
  JSON array.
- The first array element is createSurface with a NEW unique surfaceId.
- The second is updateComponents for that same surfaceId, and one of its
  components MUST have id "root".
- Strict JSON only: double quotes, no comments, no trailing commas, no
  placeholders or ellipses.
- Keep responses compact — at most 8 components with short strings — so the
  response never gets cut off mid-JSON.''';

  final sections = <String>[
    appPrompt,
    protocol,
    outputFormat,
    ...catalog.systemPromptFragments,
    '-----A2UI_JSON_SCHEMA_START-----\n$schema\n-----A2UI_JSON_SCHEMA_END-----',
  ];

  return sections
      .map((section) => '${section.trim()}\n')
      .join(
        _sectionSeparator,
      );
}
