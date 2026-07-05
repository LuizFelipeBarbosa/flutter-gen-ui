import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:genui/genui.dart';

/// Builds the catalog of widgets the model is allowed to generate.
///
/// A [Catalog] is the model's vocabulary: each entry is a widget the model can
/// request by name. The same catalog drives both the rendered surfaces and the
/// system prompt, so the model only ever emits components this client can
/// actually build.
///
/// [BasicCatalogItems] is a ready-made set of common widgets (text, buttons,
/// lists, and so on) — enough to start without defining anything. `copyWith`
/// keeps those basics and adds your own widgets on top. The prompt fragments
/// are replaced wholesale: the framework's `basicCatalogRules` contains fenced
/// examples the A2UI parser cannot decode if imitated, so the app supplies
/// [bayhopCatalogRules] instead.
Catalog buildCatalog() => BasicCatalogItems.asCatalog().copyWith(
  newItems: [
    ...transitCatalogItems,
  ],
  systemPromptFragments: [bayhopCatalogRules, transitCatalogRules],
);
