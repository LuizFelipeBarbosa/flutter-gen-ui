import 'dart:async';

import 'package:bayhop/conversation.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

void main() {
  group('GenUiSession', () {
    test('uses the transit catalog and prompt by default', () {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
          );
        },
      );
      addTearDown(session.dispose);

      expect(modelClient.systemPrompt, contains('trip-planning engine'));
      expect(modelClient.systemPrompt, contains('TransitJourney'));
    });

    test('accepts a custom catalog builder and system prompt', () {
      var builtCatalog = false;
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        catalogBuilder: () {
          builtCatalog = true;
          return BasicCatalogItems.asCatalog(
            systemPromptFragments: ['Only render compact custom widgets.'],
          );
        },
        systemPrompt: 'You are a custom GenUI assistant.',
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
          );
        },
      );
      addTearDown(session.dispose);

      expect(builtCatalog, isTrue);
      expect(
        modelClient.systemPrompt,
        contains('Only render compact custom widgets.'),
      );
      expect(
        modelClient.systemPrompt,
        contains('You are a custom GenUI assistant.'),
      );
      expect(modelClient.systemPrompt, isNot(contains('trip-planning engine')));
    });

    test('adds the current-time prefix to typed messages', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage(' Next trains from Embarcadero ');

      expect(
        modelClient.promptLog.single,
        'Current time is 09:05. Request: Next trains from Embarcadero',
      );
    });

    test('adds normalized context text to typed messages', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        contextProvider: () => '  Nearby:   Powell St\nMode: train\t ',
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Next trains from Embarcadero');

      expect(
        modelClient.promptLog.single,
        'Current time is 09:05. Context: Nearby: Powell St Mode: train. '
        'Request: Next trains from Embarcadero',
      );
    });

    test('omits blank context text from typed messages', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        contextProvider: () => ' \n\t ',
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Next trains from Embarcadero');

      expect(
        modelClient.promptLog.single,
        'Current time is 09:05. Request: Next trains from Embarcadero',
      );
    });

    test('renders a surface from an array-in-one-fence response', () async {
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');

      final state = session.conversationState.value;
      expect(state.surfaces, ['s1']);
      expect(state.isWaiting, isFalse);
      expect(state.error, isNull);
    });

    test('retries once with a corrective prompt after a prose reply, '
        'then restores the clean request in history', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [
              'The Red Line goes straight there.',
              _surfaceResponse('s1'),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');

      expect(modelClient.promptLog, hasLength(2));
      expect(
        modelClient.promptLog[1],
        contains('Your previous reply was not valid A2UI'),
      );

      final state = session.conversationState.value;
      expect(state.surfaces, ['s1']);
      expect(state.error, isNull);

      // History keeps the clean original request, not the corrective one,
      // and the failed prose turn is gone.
      expect(modelClient.history, hasLength(2));
      expect(
        modelClient.history.first.text,
        'Current time is 09:05. Request: Downtown Berkeley to SFO',
      );
    });

    test(
      'accepts terminal prose and rolls both attempts out of history',
      () async {
        late final _ScriptedModelClient modelClient;
        final session = GenUiSession(
          modelClientBuilder: ({required systemPrompt}) {
            return modelClient = _ScriptedModelClient(
              systemPrompt: systemPrompt,
              responses: ['plain text one', 'plain text two'],
            );
          },
        );
        addTearDown(session.dispose);

        await session.sendMessage('Downtown Berkeley to SFO');

        final state = session.conversationState.value;
        expect(state.surfaces, isEmpty);
        expect(state.isWaiting, isFalse);
        expect(state.error, isNull);
        expect(state.latestText, 'plain text two');
        // Attempt 1 still receives the existing corrective retry.
        expect(modelClient.promptLog, hasLength(2));
        // Neither non-renderable attempt stays in model history.
        expect(modelClient.history, isEmpty);
      },
    );

    test('a configuration error is reported without retrying', () async {
      late final _FailingStreamModelClient modelClient;
      const message = 'Missing INCEPTION_API_KEY. Run with --dart-define.';
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _FailingStreamModelClient(
            systemPrompt: systemPrompt,
            turns: const [
              (
                chunks: <String>[],
                error: _FakeConfigException(message),
              ),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');

      expect(modelClient.promptLog, hasLength(1));
      final error = session.conversationState.value.error!;
      expect(error.kind, GenUiTurnErrorKind.config);
      expect(error.message, message);
      expect(modelClient.history, isEmpty);
    });

    test('an invalid envelope does not poison the next turn', () async {
      final session = GenUiSession(
        maxAttemptsPerTurn: 1,
        modelClientBuilder: ({required systemPrompt}) {
          return _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [
              _invalidEnvelopeResponse,
              _surfaceResponse('s2'),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('First request');
      expect(session.conversationState.value.error, isNotNull);
      expect(session.conversationState.value.surfaces, isEmpty);

      await session.sendMessage('Second request');
      final state = session.conversationState.value;
      expect(state.error, isNull);
      expect(state.surfaces, ['s2']);
    });

    test('a stream that fails after emitting a valid surface is rolled '
        'back and retried, not accepted', () async {
      late final _FailingStreamModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _FailingStreamModelClient(
            systemPrompt: systemPrompt,
            turns: [
              (
                chunks: [_surfaceResponse('s1')],
                error: const ModelResponseTruncatedException(),
              ),
              (chunks: [_surfaceResponse('s2')], error: null),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');

      final state = session.conversationState.value;
      expect(state.surfaces, ['s2']);
      expect(state.error, isNull);
      expect(modelClient.promptLog, hasLength(2));
      expect(modelClient.promptLog[1], contains('cut off'));
      // The failed attempt is fully rolled back: history keeps the clean
      // request and the successful reply, nothing from the partial stream.
      expect(
        modelClient.history.map((message) => message.text),
        [
          'Current time is 09:05. Request: Downtown Berkeley to SFO',
          _surfaceResponse('s2'),
        ],
      );
    });

    test('a failed stream on the final attempt keeps the rendered surface '
        'and records its partial reply in history', () async {
      late final _FailingStreamModelClient modelClient;
      final session = GenUiSession(
        maxAttemptsPerTurn: 1,
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _FailingStreamModelClient(
            systemPrompt: systemPrompt,
            turns: [
              (
                chunks: [_surfaceResponse('s1')],
                error: const ModelResponseTruncatedException(),
              ),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');

      final state = session.conversationState.value;
      expect(state.surfaces, ['s1']);
      expect(state.error, isNull);
      expect(state.isDegraded, isTrue);
      // Later turns must know s1 exists, or the model may reuse its id.
      expect(modelClient.history, hasLength(2));
      expect(modelClient.history.last.text, contains('"surfaceId":"s1"'));
    });

    test(
      'prose around a valid surface fails the attempt and retries',
      () async {
        late final _ScriptedModelClient modelClient;
        final session = GenUiSession(
          modelClientBuilder: ({required systemPrompt}) {
            return modelClient = _ScriptedModelClient(
              systemPrompt: systemPrompt,
              responses: [
                'Here is your trip!\n${_surfaceResponse('s1')}',
                _surfaceResponse('s2'),
              ],
            );
          },
        );
        addTearDown(session.dispose);

        await session.sendMessage('Downtown Berkeley to SFO');

        expect(modelClient.promptLog, hasLength(2));
        expect(
          modelClient.promptLog[1],
          contains('Your previous reply was not valid A2UI'),
        );
        final state = session.conversationState.value;
        expect(state.surfaces, ['s2']);
        expect(state.error, isNull);
      },
    );

    test('retryLast re-sends the failed request', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        maxAttemptsPerTurn: 1,
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [
              _invalidEnvelopeResponse,
              _surfaceResponse('s1'),
            ],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');
      expect(session.conversationState.value.error, isNotNull);

      session.retryLast();
      await _waitFor(() => session.conversationState.value.error == null);

      expect(session.conversationState.value.surfaces, ['s1']);
      expect(modelClient.promptLog, hasLength(2));
      expect(modelClient.promptLog[1], modelClient.promptLog[0]);
    });

    test('an invalid-but-rendered surface is retried once, then accepted '
        'without an auto-repair loop', () async {
      late final _ScriptedModelClient modelClient;
      final invalidSurface = _responseFor(
        's1',
        components: [
          '{"id":"root","component":"NotARealWidget"}',
        ],
      );
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [invalidSurface, invalidSurface],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Downtown Berkeley to SFO');
      // Give a hypothetical repair loop time to fire a third request.
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);

      // One retry, no controller-driven repair turns beyond it.
      expect(modelClient.promptLog, hasLength(2));
      final state = session.conversationState.value;
      expect(state.surfaces, isNotEmpty);
      expect(state.error, isNull);
      expect(state.isDegraded, isTrue);

      await session.sendMessage('Show another route');
      expect(session.conversationState.value.isDegraded, isFalse);
    });

    test('prunes long history before a successful turn', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);
      _seedHistory(modelClient.history);

      await session.sendMessage('Downtown Berkeley to SFO');

      expect(modelClient.history, hasLength(26));
      expect(modelClient.history.first.role, MessageRole.user);
      expect(modelClient.history.first.text, 'seed-36');
    });

    test('failed attempts roll back to the pruned history boundary', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: ['plain text one', 'plain text two'],
          );
        },
      );
      addTearDown(session.dispose);
      _seedHistory(modelClient.history);

      await session.sendMessage('Downtown Berkeley to SFO');

      expect(modelClient.history, hasLength(24));
      expect(modelClient.history.first.role, MessageRole.user);
      expect(modelClient.history.first.text, 'seed-36');
    });

    test('resetConversation clears history, surfaces, and state', () async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_surfaceResponse('s1'), _surfaceResponse('s1')],
          );
        },
      );
      addTearDown(session.dispose);

      await session.sendMessage('Explore Oakland');
      expect(session.conversationState.value.surfaces, ['s1']);
      expect(modelClient.history, hasLength(2));

      await session.resetConversation();

      final state = session.conversationState.value;
      expect(state.surfaces, isEmpty);
      expect(state.isWaiting, isFalse);
      expect(state.latestText, isEmpty);
      expect(state.error, isNull);
      expect(modelClient.history, isEmpty);

      // A fresh conversation may safely reuse surface ids from before the
      // reset — nothing stale is left to collide with.
      await session.sendMessage('Explore Tokyo');
      expect(session.conversationState.value.surfaces, ['s1']);
      expect(modelClient.history, hasLength(2));
    });

    test('resetConversation waits for an in-flight turn', () async {
      late final _BlockingModelClient modelClient;
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _BlockingModelClient(
            systemPrompt: systemPrompt,
          );
        },
      );
      addTearDown(session.dispose);

      final send = session.sendMessage('First request');
      await modelClient.waitForStartedCount(1);

      var resetDone = false;
      final reset = session.resetConversation().then((_) => resetDone = true);
      await Future<void>.delayed(Duration.zero);
      expect(resetDone, isFalse);

      modelClient.completeCurrent(_surfaceResponse('s1'));
      await send;
      await reset;

      expect(session.conversationState.value.surfaces, isEmpty);
      expect(modelClient.history, isEmpty);
    });

    test('serializes back-to-back sends through one model stream', () async {
      late final _BlockingModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 9, 5),
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _BlockingModelClient(
            systemPrompt: systemPrompt,
          );
        },
      );
      addTearDown(session.dispose);

      final firstSend = session.sendMessage('First request');
      final secondSend = session.sendMessage('Second request');

      await modelClient.waitForStartedCount(1);
      expect(modelClient.maxActiveGenerations, 1);
      expect(
        modelClient.history.map((message) => message.text),
        ['Current time is 09:05. Request: First request'],
      );

      modelClient.completeCurrent(_surfaceResponse('s1'));
      await firstSend;
      await modelClient.waitForStartedCount(2);

      expect(modelClient.maxActiveGenerations, 1);
      expect(
        modelClient.history.map((message) => message.text),
        [
          'Current time is 09:05. Request: First request',
          _surfaceResponse('s1'),
          'Current time is 09:05. Request: Second request',
        ],
      );

      modelClient.completeCurrent(_surfaceResponse('s2'));
      await secondSend;
    });

    testWidgets('adds the current-time prefix to button interactions', (
      tester,
    ) async {
      late final _ScriptedModelClient modelClient;
      final session = GenUiSession(
        currentTime: () => DateTime(2026, 6, 26, 21, 7),
        contextProvider: () => '  Nearby: Embarcadero\n ',
        modelClientBuilder: ({required systemPrompt}) {
          return modelClient = _ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: [_buttonSurfaceResponse, _surfaceResponse('s2')],
          );
        },
      );
      addTearDown(session.dispose);

      unawaited(session.sendMessage('Show departure controls'));
      await _pumpUntil(
        tester,
        () => session.conversationState.value.surfaces.contains('main'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Surface(surfaceContext: session.contextFor('main')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await _pumpUntil(tester, () => modelClient.promptLog.length >= 2);

      final prompt = modelClient.promptLog[1];
      expect(
        prompt,
        startsWith(
          'Current time is 21:07. Context: Nearby: Embarcadero. Request: ',
        ),
      );
      expect(prompt, contains('"name":"refresh_departures"'));
      expect(prompt, contains('"sourceComponentId":"root"'));
    });
  });
}

Future<void> _waitFor(bool Function() condition) async {
  for (var attempts = 0; attempts < 50; attempts++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }

  fail('Condition was not met before the wait limit.');
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition,
) async {
  for (var attempts = 0; attempts < 40; attempts++) {
    if (condition()) return;
    await tester.pump(const Duration(milliseconds: 10));
  }

  fail('Condition was not met before the pump limit.');
}

void _seedHistory(List<ModelMessage> history) {
  for (var i = 0; i < 60; i++) {
    history.add(
      i.isEven ? ModelMessage.user('seed-$i') : ModelMessage.model('seed-$i'),
    );
  }
}

/// A model client that replays scripted responses and records every prompt.
///
/// Turns beyond the scripted list answer with a fresh valid surface, so tests
/// only script the turns they care about.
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
    yield turn < responses.length
        ? responses[turn]
        : _surfaceResponse('auto-$turn');
  }

  @override
  void dispose() {}
}

/// A model client whose scripted turns can throw mid-stream after yielding
/// their chunks, to simulate timeouts and truncation on a partial response.
class _FailingStreamModelClient extends ModelClient {
  _FailingStreamModelClient({
    required super.systemPrompt,
    required this.turns,
  });

  final List<({List<String> chunks, Exception? error})> turns;
  final promptLog = <String>[];
  var _turn = 0;

  @override
  Stream<String> generateResponse() async* {
    promptLog.add(history.last.text);
    final turn = turns[_turn++];
    for (final chunk in turn.chunks) {
      yield chunk;
    }
    final error = turn.error;
    if (error != null) throw error;
  }

  @override
  void dispose() {}
}

class _FakeConfigException implements ModelConfigurationException {
  const _FakeConfigException(this.message);

  @override
  final String message;
}

class _BlockingModelClient extends ModelClient {
  _BlockingModelClient({required super.systemPrompt});

  final _startWaiters = <Completer<void>>[];
  Completer<String>? _currentResponse;
  int _startedGenerations = 0;
  int _activeGenerations = 0;
  int maxActiveGenerations = 0;

  Future<void> waitForStartedCount(int count) async {
    if (_startedGenerations >= count) return;

    final completer = Completer<void>();
    _startWaiters.add(completer);
    await completer.future;
  }

  void completeCurrent(String response) {
    final currentResponse = _currentResponse;
    if (currentResponse == null) {
      fail('No model response is waiting.');
    }

    _currentResponse = null;
    currentResponse.complete(response);
  }

  @override
  Stream<String> generateResponse() async* {
    _startedGenerations++;
    _activeGenerations++;
    if (_activeGenerations > maxActiveGenerations) {
      maxActiveGenerations = _activeGenerations;
    }
    _completeReadyStartWaiters();

    final response = Completer<String>();
    _currentResponse = response;

    try {
      final text = await response.future;
      if (text.isNotEmpty) yield text;
    } finally {
      _activeGenerations--;
    }
  }

  void _completeReadyStartWaiters() {
    for (final waiter in _startWaiters) {
      if (!waiter.isCompleted) waiter.complete();
    }
    _startWaiters.clear();
  }

  @override
  void dispose() {}
}

String _surfaceResponse(String surfaceId) => _responseFor(
  surfaceId,
  components: ['{"id":"root","component":"Text","text":"ok"}'],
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

const _buttonSurfaceResponse =
    '''
```json
[
  {"version":"v0.9","createSurface":{"surfaceId":"main","catalogId":"$basicCatalogId","sendDataModel":true}},
  {"version":"v0.9","updateComponents":{"surfaceId":"main","components":[{"id":"root","component":"Button","child":"label","action":{"event":{"name":"refresh_departures"}}},{"id":"label","component":"Text","text":"Refresh departures"}]}}
]
```
''';

const _invalidEnvelopeResponse = '''
```json
[{"version":"v0.9"}]
```
''';
