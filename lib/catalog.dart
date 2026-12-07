import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:genui/genui.dart';

Catalog buildCatalog() => BasicCatalogItems.asCatalog().copyWith(
  newItems: transitCatalogItems,
  systemPromptFragments: [bayhopCatalogRules, transitCatalogRules],
);
