import 'package:bayhop/conversation.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import 'support/fakes.dart';

void main() {
  (GenUiSession, ScriptedModelClient) makeSession([
    List<String> responses = const [],
  ]) {
    late ScriptedModelClient client;
    final session = GenUiSession(
      catalogBuilder: BasicCatalogItems.asCatalog,
      currentTime: () => DateTime(2026, 7, 10, 12),
      modelClientBuilder: ({required systemPrompt}) => client =
          ScriptedModelClient(systemPrompt: systemPrompt, responses: responses),
    );
    addTearDown(session.dispose);
    return (session, client);
  }

  group('GenUiSession.restoreConversation', () {
    test(
      'restores a valid transcript/surface and allows a follow-up turn',
      () async {
        final (s, c) = makeSession([validSurfaceResponse('next')]);
        final history = [
          const ModelMessage.user('stored request'),
          ModelMessage.model(validSurfaceResponse('restored')),
        ];
        expect(await s.restoreConversation(history), isTrue);
        final st = s.conversationState.value;
        expect(st.surfaces, ['restored']);
        expect(st.isWaiting, isFalse);
        expect(st.isDegraded, isFalse);
        expect(st.error, isNull);
        expect(
          c.history.map((m) => (m.role, m.text)),
          history.map((m) => (m.role, m.text)),
        );

        await s.sendMessage('continue');
        expect(c.promptLog.single, contains('Request: continue'));
        expect(s.conversationState.value.surfaces, ['restored', 'next']);
        expect(c.history, hasLength(4));
      },
    );

    final invalidCases = <String, List<ModelMessage>>{
      'without model message': const [ModelMessage.user('only a user')],
      'with unparseable text': const [ModelMessage.model('not A2UI')],
      'with unknown component': [
        ModelMessage.model(invalidSurfaceResponse('bad')),
      ],
    };
    for (final MapEntry(:key, :value) in invalidCases.entries) {
      test('fails cleanly $key', () async {
        final (s, c) = makeSession();
        expect(await s.restoreConversation(value), isFalse);
        final st = s.conversationState.value;
        expect(st.surfaces, isEmpty);
        expect(st.latestText, isEmpty);
        expect(st.error, isNull);
        expect(c.history, isEmpty);
      });
    }
  });
}
