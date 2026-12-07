import 'package:bayhop/catalog.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';
import '../support/fakes.dart';

void main() {
  Future<void> run(
    WidgetTester t,
    String id,
    String json, [
    String pre = '',
  ]) async {
    final env = canonicalA2uiEnvelope(
      surfaceId: id,
      catalogId: buildCatalog().catalogId ?? basicCatalogId,
      componentsJson: json,
    );
    final s = GenUiSession(
      maxAttemptsPerTurn: 1,
      modelClientBuilder: ({required systemPrompt}) => ScriptedModelClient(
        systemPrompt: systemPrompt,
        responses: ['$pre$env'],
      ),
    );
    addTearDown(s.dispose);
    await s.sendMessage('test');
    final st = s.conversationState.value;
    expect(st.error, isNull);
    expect(st.surfaces, isNotEmpty);
    expect(st.isDegraded, isTrue);

    final surface = Surface(surfaceContext: s.contextFor(st.surfaces.single));
    await pumpApp(t, SingleChildScrollView(child: surface));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
  }

  testWidgets('unknown component degrades to fallback', (t) async {
    await run(t, 'unknown', '[{"id":"root","component":"NoSuchComponent"}]');
    expect(find.text('An error occurred'), findsOneWidget);
  });

  testWidgets('prose plus transit card degrades and renders', (t) async {
    final json = transitJourneyItem.exampleData.first();
    await run(t, 'prose', json, 'Here is your trip!\n');
    expect(find.textContaining('SFO'), findsWidgets);
  });
}
