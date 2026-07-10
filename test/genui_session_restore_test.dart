import 'package:bayhop/conversation.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  group('GenUiSession.restoreConversation', () {
    test('restores a valid transcript and surface', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        catalogBuilder: BasicCatalogItems.asCatalog,
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: const [],
          );
        },
      );
      addTearDown(session.dispose);
      final history = [
        const ModelMessage.user('stored request'),
        ModelMessage.model(_surfaceResponse('restored')),
      ];

      final restored = await session.restoreConversation(history);

      expect(restored, isTrue);
      final state = session.conversationState.value;
      expect(state.surfaces, ['restored']);
      expect(state.isWaiting, isFalse);
      expect(state.isDegraded, isFalse);
      expect(state.error, isNull);
      expect(
        modelClient.history.map((message) => (message.role, message.text)),
        history.map((message) => (message.role, message.text)),
      );
    });

    final invalidHistories = <String, List<ModelMessage>>{
      'without a model message': const [ModelMessage.user('only a user')],
      'with unparseable model text': const [
        ModelMessage.model('not an A2UI response'),
      ],
      'with an unknown component': [
        ModelMessage.model(
          _responseFor(
            'invalid',
            components: const [
              '{"id":"root","component":"UnknownComponent"}',
            ],
          ),
        ),
      ],
    };
    for (final MapEntry(:key, :value) in invalidHistories.entries) {
      test('fails cleanly $key', () async {
        late final _ScriptedModelClient modelClient;
        final session = GenUiSession(
          catalogBuilder: BasicCatalogItems.asCatalog,
          modelClientBuilder: ({required systemPrompt}) {
            return modelClient = _ScriptedModelClient(
              systemPrompt: systemPrompt,
              responses: const [],
            );
          },
        );
        addTearDown(session.dispose);

        final restored = await session.restoreConversation(value);

        expect(restored, isFalse);
        final state = session.conversationState.value;
        expect(state.surfaces, isEmpty);
        expect(state.isWaiting, isFalse);
        expect(state.isDegraded, isFalse);
        expect(state.latestText, isEmpty);
        expect(state.error, isNull);
        expect(modelClient.history, isEmpty);
      });
    }

    test('allows a normal turn after restoring', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        catalogBuilder: BasicCatalogItems.asCatalog,
        currentTime: () => DateTime(2026, 7, 10, 12),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('next')],
          );
        },
      );
      addTearDown(session.dispose);

      expect(
        await session.restoreConversation([
          const ModelMessage.user('stored request'),
          ModelMessage.model(_surfaceResponse('restored')),
        ]),
        isTrue,
      );
      await session.sendMessage('continue');

      expect(modelClient.promptLog, hasLength(1));
      expect(modelClient.promptLog.single, contains('Request: continue'));
      expect(session.conversationState.value.surfaces, ['restored', 'next']);
      expect(modelClient.history, hasLength(4));
    });
  });
}

class _ScriptedModelClient extends ModelClient {
  _ScriptedModelClient({
    required super.systemPrompt,
    required this.responses,
  });

  final List<String> responses;
  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final turn = _turn++;
    if (turn < responses.length) yield responses[turn];
  }

  @override
  void dispose() {}
}

String _surfaceResponse(String surfaceId) => _responseFor(
  surfaceId,
  components: const ['{"id":"root","component":"Text","text":"ok"}'],
);

String _responseFor(
  String surfaceId, {
  required List<String> components,
}) {
  return '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"$surfaceId","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"$surfaceId","components":[${components.join(',')}]}}
]
```
''';
}
