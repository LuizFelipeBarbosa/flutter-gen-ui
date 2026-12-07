import 'package:genui/genui.dart';

/// Basic A2UI catalog items removed from BayHop catalogs because they either
/// conflict with BayHop's grounding rules (raw Image URLs) or bloat the system
/// prompt schema without improving transit/explore UIs.
final List<CatalogItem> prunedBasicCatalogItems = [
  BasicCatalogItems.audioPlayer,
  BasicCatalogItems.image,
  BasicCatalogItems.video,
  BasicCatalogItems.dateTimeInput,
  BasicCatalogItems.icon,
  BasicCatalogItems.list,
];

/// Curated basic catalog retaining composable layout and interactive controls
/// (`Column`, `Row`, `Card`, `Text`, `Button`, `Tabs`, `Divider`, `CheckBox`,
/// `Slider`, `ChoicePicker`, `TextField`, `Modal`) plus all built-in functions.
Catalog buildBayHopBaseCatalog({
  required List<CatalogItem> customItems,
  required List<String> systemPromptFragments,
}) => BasicCatalogItems.asCatalog()
    .copyWithout(itemsToRemove: prunedBasicCatalogItems)
    .copyWith(
      newItems: customItems,
      systemPromptFragments: systemPromptFragments,
    );
