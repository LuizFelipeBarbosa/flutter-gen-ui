@Timeout(Duration(minutes: 5))
library;

import 'package:bayhop/catalog.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/explore/explore_catalog.dart';
import 'package:bayhop/explore/explore_prompt.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Live smoke test against the real Inception Mercury 2 API.
///
/// Skipped by default (no network calls in CI). Run manually to verify the
/// prompt ↔ parser contract holds against the live model:
///
///   flutter test test/live_genui_smoke_test.dart \
///     --dart-define-from-file=.env \
///     --dart-define=RUN_LIVE_GENUI_SMOKE=true
const bool _runLive = bool.fromEnvironment('RUN_LIVE_GENUI_SMOKE');

void main() {
  const skipReason = _runLive
      ? null
      : 'Live API smoke test; pass --dart-define=RUN_LIVE_GENUI_SMOKE=true '
            'and --dart-define-from-file=.env to run.';

  test('transit cold-start requests render a surface reliably', () async {
    for (var attempt = 1; attempt <= 2; attempt++) {
      final session = GenUiSession(
        modelClientBuilder: InceptionModelClient.new,
      );

      await session.sendMessage('Downtown Berkeley to SFO, leave now');
      final state = session.conversationState.value;

      // Manual smoke output for the person running the live check.
      // ignore: avoid_print
      print(
        'LIVE transit run $attempt: surfaces=${state.surfaces} '
        'error=${state.error?.kind}/${state.error?.message}',
      );
      expect(
        state.surfaces,
        isNotEmpty,
        reason:
            'Cold-start transit run $attempt rendered no surface: '
            '${state.error?.message}',
      );
      expect(state.error, isNull);

      session.dispose();
    }
  }, skip: skipReason);

  test('explore cold-start request renders a surface', () async {
    final session = GenUiSession(
      catalogBuilder: buildExploreCatalog,
      systemPrompt: exploreSystemPrompt,
      modelClientBuilder: InceptionModelClient.new,
    );
    addTearDown(session.dispose);

    await session.sendMessage('Plan a playful Oakland food crawl');
    final state = session.conversationState.value;

    // Manual smoke output for the person running the live check.
    // ignore: avoid_print
    print(
      'LIVE explore run: surfaces=${state.surfaces} '
      'error=${state.error?.kind}/${state.error?.message}',
    );
    expect(state.surfaces, isNotEmpty);
    expect(state.error, isNull);
  }, skip: skipReason);

  test('the transit catalog builds', () {
    // Keeps this file exercised in normal runs even when live tests skip.
    expect(buildCatalog().items, isNotEmpty);
  });
}
