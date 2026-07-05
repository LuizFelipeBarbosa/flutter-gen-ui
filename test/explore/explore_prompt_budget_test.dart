import 'package:bayhop/catalog.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/prompt.dart' as transit;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('assembled explore system prompt stays within the proven budget', () {
    final explorePrompt = buildGenUiSystemPrompt(
      catalog: buildExploreCatalog(),
      appPrompt: exploreSystemPrompt,
    );
    final transitPrompt = buildGenUiSystemPrompt(
      catalog: buildCatalog(),
      appPrompt: transit.systemPrompt,
    );

    // The dominant cost is the generated A2UI schema (the basic catalog
    // alone is ~74K chars pretty-printed); the transit prompt has shipped at
    // this scale against mercury-2 since the July 2026 rework, so it is the
    // proven reference point. This probe catches runaway growth in the
    // explore catalog/prompt: if it fails, trim schema field descriptions
    // first, then optional ContextInfoPanel fields.
    expect(
      explorePrompt.length,
      lessThan(125000),
      reason:
          'Assembled explore system prompt is ${explorePrompt.length} chars; '
          'trim schema descriptions or prompt sections.',
    );
    expect(
      explorePrompt.length,
      lessThan(transitPrompt.length * 1.2),
      reason:
          'Explore prompt (${explorePrompt.length}) should stay within ~20% '
          'of the proven transit prompt (${transitPrompt.length}).',
    );
  });
}
