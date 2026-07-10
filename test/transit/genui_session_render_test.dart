import 'package:bayhop/catalog.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/transit/transit_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../genui_render_harness.dart';

void main() {
  testWidgets('terminal unknown component degrades and renders a fallback', (
    tester,
  ) async {
    final catalog = buildCatalog();
    final response = canonicalA2uiEnvelope(
      surfaceId: 'unknown-component',
      catalogId: catalog.catalogId ?? basicCatalogId,
      componentsJson: '[{"id":"root","component":"NoSuchComponent"}]',
    );
    final session = GenUiSession(
      maxAttemptsPerTurn: 1,
      modelClientBuilder: ({required systemPrompt}) => _ScriptedModelClient(
        systemPrompt: systemPrompt,
        responses: [response],
      ),
    );
    addTearDown(session.dispose);

    await session.sendMessage('Render an unsupported component');

    final state = session.conversationState.value;
    expect(state.error, isNull);
    expect(state.surfaces, isNotEmpty);
    expect(state.isDegraded, isTrue);

    await _pumpSessionSurface(tester, session, state.surfaces.single);

    // Pinned genui 0.9.2 behavior: Catalog.buildWidget throws for the unknown
    // type, Surface catches it and renders FallbackWidget instead of letting
    // a synchronous exception escape through the widget test.
    expect(tester.takeException(), isNull);
    expect(find.text('An error occurred'), findsOneWidget);
  });

  testWidgets('terminal prose plus a real transit card degrades and renders', (
    tester,
  ) async {
    final catalog = buildCatalog();
    final validEnvelope = canonicalA2uiEnvelope(
      surfaceId: 'prose-transit',
      catalogId: catalog.catalogId ?? basicCatalogId,
      componentsJson: transitJourneyItem.exampleData.first(),
    );
    final session = GenUiSession(
      maxAttemptsPerTurn: 1,
      modelClientBuilder: ({required systemPrompt}) => _ScriptedModelClient(
        systemPrompt: systemPrompt,
        responses: ['Here is your trip!\n$validEnvelope'],
      ),
    );
    addTearDown(session.dispose);

    await session.sendMessage('Downtown Berkeley to SFO');

    final state = session.conversationState.value;
    expect(state.error, isNull);
    expect(state.surfaces, isNotEmpty);
    expect(state.isDegraded, isTrue);

    await _pumpSessionSurface(tester, session, state.surfaces.single);

    expect(tester.takeException(), isNull);
    expect(find.textContaining('SFO'), findsWidgets);
  });
}

Future<void> _pumpSessionSurface(
  WidgetTester tester,
  GenUiSession session,
  String surfaceId,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: Surface(surfaceContext: session.contextFor(surfaceId)),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// Replays complete model responses while the base client owns history.
class _ScriptedModelClient extends ModelClient {
  _ScriptedModelClient({
    required super.systemPrompt,
    this.responses = const [],
  });

  final List<String> responses;
  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final turn = _turn++;
    yield turn < responses.length ? responses[turn] : responses.last;
  }

  @override
  void dispose() {}
}
