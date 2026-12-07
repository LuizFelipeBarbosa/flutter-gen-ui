import 'package:genui/genui.dart';

const String bayhopCatalogRules = '''
REQUIRED PROPERTIES: include ALL required properties for every component.
- 'Text' requires 'text'.
- 'Button' requires 'action'.
- 'TextField', 'CheckBox', and other inputs require 'label'.
- 'SectionCard' requires 'title' and 'children' (matching component ids).

Component & DataModel rules:
- Exactly one component on a surface MUST have id "root", or nothing renders.
- Never nest components inside createSurface; all content goes in updateComponents.
- Every id referenced in a children list (Column, Row, SectionCard, Tabs, etc.) must match a component id in the same surface.
- Never invent image URLs; photos come only from Google Places via placeQuery.
''';

const String _sectionSeparator = '\n-------------------------------------\n\n';

String buildGenUiSystemPrompt({
  required Catalog catalog,
  required String appPrompt,
}) {
  final catalogId = catalog.catalogId ?? basicCatalogId;
  // Compact JSON (no multi-line pretty-print indentation) cuts prompt size by
  // ~45-55% so the model spends attention on creative composition instead of
  // schema whitespace.
  final schema = A2uiMessage.a2uiMessageSchema(catalog).toJson();

  final protocol =
      '''
A2UI PROTOCOL:
Control the UI by emitting A2UI JSON messages (three types):
- createSurface: opens a new surface with a NEW unique "surfaceId" ("s1", "s2", ...), "catalogId": "$catalogId", and "sendDataModel": true.
- updateComponents: adds or updates components on "surfaceId". Must include id "root" on a new surface. On an existing active surface, you may patch only the changed components (and updated parent children lists) in place!
- updateDataModel: initializes or updates reactive client state at "path" (default "/") on "surfaceId" so bound inputs (Slider, CheckBox, ChoicePicker, TextField, QuickBuilderCard) and dynamic labels work interactively without round-trips.

Surface lifecycle:
- For a brand-new topic, destination, or initial overview: emit createSurface (new unique surfaceId) + updateComponents (+ optional updateDataModel).
- For a remix, tweak, or swap on the Active surface supplied in context (e.g. "make it cheaper", "swap stop 2", "show step-free"): you MAY patch the active surfaceId directly with updateComponents / updateDataModel instead of rebuilding everything from scratch.
- If tools are provided, call them first to ground real places, routes, or live departures before emitting the final A2UI JSON block. Otherwise do not invent unknown facts.''';

  final outputFormat =
      '''
OUTPUT FORMAT (follow exactly):
Reply with a single fenced json code block containing one JSON array of A2UI messages, and nothing else — no prose or text outside the fence. Match the layout creatively to the user's intent using specialized catalog widgets AND composable containers (Tabs, SectionCard, ComparisonMatrix, StatStrip, QuickBuilderCard, Row, Column):

```json
[
  {"version": "v0.9", "createSurface": {"surfaceId": "s1", "catalogId": "$catalogId", "sendDataModel": true}},
  {"version": "v0.9", "updateComponents": {"surfaceId": "s1", "components": [
    {"id": "root", "component": "Column", "align": "stretch", "children": ["stats", "section"]},
    {"id": "stats", "component": "StatStrip", "items": [{"label": "Time", "value": "45 min", "icon": "time", "tone": "accent"}, {"label": "Walk", "value": "0.6 km", "icon": "walk", "tone": "good"}]},
    {"id": "section", "component": "SectionCard", "title": "Quick answer", "tone": "ai", "children": ["intro"]},
    {"id": "intro", "component": "Text", "text": "Short answer here."}
  ]}}
]
```

Hard rules:
- One fenced json block per response containing one JSON array of valid A2UI messages.
- Strict JSON only: double quotes, no comments, no trailing commas, no placeholders.
- Keep responses crisp and purposeful (typically 4-16 components, at most 18) with tight copy so output stays fast and never truncates.''';

  return [
    appPrompt,
    protocol,
    outputFormat,
    ...catalog.systemPromptFragments,
    '-----A2UI_JSON_SCHEMA_START-----\n$schema\n-----A2UI_JSON_SCHEMA_END-----',
  ].map((s) => '${s.trim()}\n').join(_sectionSeparator);
}
