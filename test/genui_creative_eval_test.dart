@Timeout(Duration(minutes: 6))
library;

import 'package:bayhop/catalog.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/genui_system_prompt.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/prompt.dart' as transit;
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

const bool _runLive = bool.fromEnvironment('RUN_LIVE_GENUI_SMOKE');

class CreativeEvalScore {
  const CreativeEvalScore({
    required this.prompt,
    required this.validSurface,
    required this.componentCount,
    required this.uniqueTypes,
    required this.usesCreativePrimitives,
    required this.elapsedMs,
  });

  final String prompt;
  final bool validSurface;
  final int componentCount;
  final Set<String> uniqueTypes;
  final bool usesCreativePrimitives;
  final int elapsedMs;

  @override
  String toString() =>
      'Eval("$prompt"): valid=$validSurface, comps=$componentCount, '
      'types=${uniqueTypes.length} (${uniqueTypes.join(",")}), '
      'creative=$usesCreativePrimitives, ${elapsedMs}ms';
}

const _creativeTypes = {
  'SectionCard',
  'ComparisonMatrix',
  'StatStrip',
  'QuickBuilderCard',
  'Tabs',
  'InteractiveGameCard',
  'MapSpotlight',
};

CreativeEvalScore scoreSurface(
  String prompt,
  SurfaceDefinition? def,
  int elapsedMs,
) {
  if (def == null || !def.components.containsKey('root')) {
    return CreativeEvalScore(
      prompt: prompt,
      validSurface: false,
      componentCount: 0,
      uniqueTypes: const {},
      usesCreativePrimitives: false,
      elapsedMs: elapsedMs,
    );
  }
  final types = {for (final c in def.components.values) c.type};
  return CreativeEvalScore(
    prompt: prompt,
    validSurface: true,
    componentCount: def.components.length,
    uniqueTypes: types,
    usesCreativePrimitives: types.any(_creativeTypes.contains),
    elapsedMs: elapsedMs,
  );
}

void main() {
  test('offline prompt footprint stays lean after schema slimming', () {
    final trPrompt = buildGenUiSystemPrompt(
      catalog: buildCatalog(),
      appPrompt: transit.systemPrompt,
    );
    final exPrompt = buildGenUiSystemPrompt(
      catalog: buildExploreCatalog(),
      appPrompt: exploreSystemPrompt,
    );
    // Previous pretty-printed full basic catalog was ~95k-125k chars.
    expect(trPrompt.length, lessThan(50000));
    expect(exPrompt.length, lessThan(55000));
    expect(defaultInceptionModelId, 'mercury-3');
  });

  const skipReason = _runLive
      ? null
      : 'Live Mercury 3 creative eval; pass '
            '--dart-define=RUN_LIVE_GENUI_SMOKE=true '
            'and --dart-define-from-file=.env to run.';

  test('live Mercury 3 creative eval scorecard', () async {
    final cases = <(String, bool)>[
      (
        'Downtown Berkeley to SFO, compare BART vs rideshare/bus trade-offs',
        false,
      ),
      ('Compare Mission vs North Beach for tonight in San Francisco', true),
      ('Make a 3x3 Transit Bingo game for San Francisco', true),
      ('Build a fun 3-question SF transit trivia quiz', true),
      (
        'Not sure what to do this Saturday in Lisbon, help me pick a vibe',
        true,
      ),
    ];

    var passed = 0;
    for (final (prompt, isExplore) in cases) {
      final sw = Stopwatch()..start();
      final session = GenUiSession(
        catalogBuilder: isExplore ? buildExploreCatalog : buildCatalog,
        systemPrompt: isExplore ? exploreSystemPrompt : transit.systemPrompt,
        contextProvider: isExplore
            ? () =>
                  'City: San Francisco, US. Local time: Sat 14:30. '
                  'Weather: 17C Sunny.'
            : null,
        modelClientBuilder: InceptionModelClient.new,
      );
      await session.sendMessage(prompt);
      sw.stop();
      final st = session.conversationState.value;
      final sid = st.surfaces.lastOrNull;
      final def = sid == null ? null : session.contextFor(sid).definition.value;
      final score = scoreSurface(prompt, def, sw.elapsedMilliseconds);
      // Manual eval scorecard output.
      // ignore: avoid_print
      print(score);
      if (score.validSurface) passed++;
      session.dispose();
    }
    expect(passed, greaterThanOrEqualTo(4));
  }, skip: skipReason);
}
