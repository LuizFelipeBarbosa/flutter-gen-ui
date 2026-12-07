import 'package:bayhop/genui/creative_catalog_widgets.dart';
import 'package:bayhop/genui_basic_catalog.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:genui/genui.dart';

Catalog buildCatalog() => buildBayHopBaseCatalog(
  customItems: [...transitCatalogItems, ...creativeCatalogItems],
  systemPromptFragments: [
    bayhopCatalogRules,
    transitCatalogRules,
    creativeCatalogRules,
  ],
);
