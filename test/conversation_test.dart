import 'dart:async';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import 'support/fakes.dart';

void main() {
  final t0 = DateTime(2026, 6, 26, 9, 5);

  (GenUiSession, ScriptedModelClient) makeSession({
    List<String> responses = const [],
    Stream<String> Function(int turn, String prompt)? onGenerate,
    GenUiCatalogBuilder? catalogBuilder,
    String? systemPrompt,
    GenUiContextProvider? contextProvider,
    DateTime Function()? currentTime,
    int maxAttemptsPerTurn = 2,
  }) {
    late ScriptedModelClient client;
    final session = GenUiSession(
      catalogBuilder: catalogBuilder,
      systemPrompt: systemPrompt ?? 'Default',
      contextProvider: contextProvider,
      currentTime: currentTime ?? () => t0,
      maxAttemptsPerTurn: maxAttemptsPerTurn,
      modelClientBuilder: ({required systemPrompt}) =>
          client = ScriptedModelClient(
            systemPrompt: systemPrompt,
            responses: responses,
            onGenerate: onGenerate,
          ),
    );
    addTearDown(session.dispose);
    return (session, client);
  }

  group('GenUiSession', () {
    test('uses transit catalog/prompt by default and supports custom ones', () {
      late ScriptedModelClient defaultClient;
      final defaultSession = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) =>
            defaultClient = ScriptedModelClient(systemPrompt: systemPrompt),
      );
      addTearDown(defaultSession.dispose);
      expect(defaultClient.systemPrompt, contains('trip-planning engine'));
      expect(defaultClient.systemPrompt, contains('TransitJourney'));

      var built = false;
      final (_, customClient) = makeSession(
        catalogBuilder: () {
          built = true;
          return BasicCatalogItems.asCatalog(
            systemPromptFragments: ['Only render compact custom widgets.'],
          );
        },
        systemPrompt: 'Custom assistant.',
      );
      expect(built, isTrue);
      expect(customClient.systemPrompt, contains('compact custom widgets'));
      expect(customClient.systemPrompt, contains('Custom assistant.'));
      expect(
        customClient.systemPrompt,
        isNot(contains('trip-planning engine')),
      );
    });

    test('prefixes typed messages with time and normalized context', () async {
      final (s1, c1) = makeSession(responses: [validSurfaceResponse('s1')]);
      await s1.sendMessage(' Next trains from Embarcadero ');
      expect(
        c1.promptLog.single,
        'Current time is 09:05. Request: Next trains from Embarcadero',
      );

      final (s2, c2) = makeSession(
        contextProvider: () => '  Nearby:   Powell St\nMode: train\t ',
        responses: [validSurfaceResponse('s1')],
      );
      await s2.sendMessage('Next trains');
      expect(
        c2.promptLog.single,
        'Current time is 09:05. Context: Nearby: Powell St Mode: train. '
        'Request: Next trains',
      );

      final (s3, c3) = makeSession(
        contextProvider: () => ' \n\t ',
        responses: [validSurfaceResponse('s1')],
      );
      await s3.sendMessage('Next trains');
      expect(
        c3.promptLog.single,
        'Current time is 09:05. Request: Next trains',
      );
    });

    test(
      'renders surface, retries prose once, and restores clean history',
      () async {
        final (s, c) = makeSession(
          responses: ['Red Line goes there.', validSurfaceResponse('s1')],
        );
        await s.sendMessage('Downtown Berkeley to SFO');

        expect(c.promptLog, hasLength(2));
        expect(
          c.promptLog[1],
          contains('Your previous reply was not valid A2UI'),
        );
        expect(s.conversationState.value.surfaces, ['s1']);
        expect(s.conversationState.value.error, isNull);
        expect(c.history, hasLength(2));
        expect(
          c.history.first.text,
          'Current time is 09:05. Request: Downtown Berkeley to SFO',
        );
      },
    );

    test(
      'accepts terminal prose and rolls both attempts out of history',
      () async {
        final (s, c) = makeSession(responses: ['plain one', 'plain two']);
        await s.sendMessage('Berkeley to SFO');

        final st = s.conversationState.value;
        expect(st.surfaces, isEmpty);
        expect(st.error, isNull);
        expect(st.latestText, 'plain two');
        expect(c.promptLog, hasLength(2));
        expect(c.history, isEmpty);
      },
    );

    test('config and non-retryable API errors fail without retrying', () async {
      final (s1, c1) = makeSession(
        onGenerate: (_, _) => Stream.error(
          const _ConfigError('Missing INCEPTION_API_KEY.'),
        ),
      );
      await s1.sendMessage('Berkeley to SFO');
      expect(c1.promptLog, hasLength(1));
      expect(s1.conversationState.value.error?.kind, GenUiTurnErrorKind.config);
      expect(c1.history, isEmpty);

      final (s2, c2) = makeSession(
        onGenerate: (_, _) => Stream.error(
          const InceptionApiException(
            statusCode: 401,
            message: 'Unauthorized',
            body: '',
          ),
        ),
      );
      await s2.sendMessage('Berkeley to SFO');
      expect(c2.promptLog, hasLength(1));
      expect(s2.conversationState.value.error?.kind, GenUiTurnErrorKind.api);
    });

    test(
      'invalid envelope does not poison next turn and retryLast resends',
      () async {
        const bad = '```json\n[{"version":"v0.9"}]\n```\n';
        final (s, c) = makeSession(
          maxAttemptsPerTurn: 1,
          responses: [bad, validSurfaceResponse('s1')],
        );
        await s.sendMessage('Berkeley to SFO');
        expect(s.conversationState.value.error, isNotNull);
        expect(s.conversationState.value.surfaces, isEmpty);

        s.retryLast();
        for (
          var i = 0;
          i < 40 && s.conversationState.value.error != null;
          i++
        ) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(s.conversationState.value.error, isNull);
        expect(s.conversationState.value.surfaces, ['s1']);
        expect(c.promptLog, hasLength(2));
        expect(c.promptLog[1], c.promptLog[0]);
      },
    );

    test('truncated stream retries and rolls back partial surface', () async {
      final (s, c) = makeSession(
        onGenerate: (turn, _) async* {
          if (turn == 0) {
            yield validSurfaceResponse('s1');
            throw const ModelResponseTruncatedException();
          }
          yield validSurfaceResponse('s2');
        },
      );
      await s.sendMessage('Berkeley to SFO');
      expect(s.conversationState.value.surfaces, ['s2']);
      expect(c.promptLog[1], contains('cut off'));
      expect(c.history.map((m) => m.text), [
        'Current time is 09:05. Request: Berkeley to SFO',
        validSurfaceResponse('s2'),
      ]);
    });

    test(
      'final truncated or invalid surface is accepted degraded cleanly',
      () async {
        final bad = invalidSurfaceResponse('s1');
        final (s, c) = makeSession(responses: [bad, bad]);
        await s.sendMessage('Berkeley to SFO');
        await Future<void>.delayed(Duration.zero);

        expect(c.promptLog, hasLength(2));
        expect(s.conversationState.value.isDegraded, isTrue);
        expect(s.conversationState.value.surfaces, ['s1']);
        expect(
          c.history.first.text,
          'Current time is 09:05. Request: Berkeley to SFO',
        );

        await s.sendMessage('Show another');
        expect(s.conversationState.value.isDegraded, isFalse);
      },
    );

    test('prose around a valid surface triggers a retry', () async {
      final (s, c) = makeSession(
        responses: [
          'Here is your trip!\n${validSurfaceResponse('s1')}',
          validSurfaceResponse('s2'),
        ],
      );
      await s.sendMessage('Berkeley to SFO');
      expect(c.promptLog, hasLength(2));
      expect(s.conversationState.value.surfaces, ['s2']);
    });

    test(
      'prunes long history and rolls back failed turns to boundary',
      () async {
        void seed(List<ModelMessage> h) {
          for (var i = 0; i < 60; i++) {
            h.add(
              i.isEven
                  ? ModelMessage.user('seed-$i')
                  : ModelMessage.model('seed-$i'),
            );
          }
        }

        final (s1, c1) = makeSession(responses: [validSurfaceResponse('s1')]);
        seed(c1.history);
        await s1.sendMessage('Berkeley to SFO');
        expect(c1.history, hasLength(26));
        expect(c1.history.first.role, MessageRole.user);
        expect(c1.history.first.text, 'seed-36');

        final (s2, c2) = makeSession(responses: ['plain 1', 'plain 2']);
        seed(c2.history);
        await s2.sendMessage('Berkeley to SFO');
        expect(c2.history, hasLength(24));
        expect(c2.history.first.text, 'seed-36');
      },
    );

    test(
      'resetConversation clears state, waits for in-flight turns, serializes',
      () async {
        final gates = <Completer<String>>[];
        var active = 0;
        var maxActive = 0;
        final (s, c) = makeSession(
          onGenerate: (_, _) async* {
            active++;
            if (active > maxActive) maxActive = active;
            final gate = Completer<String>();
            gates.add(gate);
            try {
              yield await gate.future;
            } finally {
              active--;
            }
          },
        );

        final send1 = s.sendMessage('First');
        final send2 = s.sendMessage('Second');
        while (gates.isEmpty) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(maxActive, 1);

        var resetDone = false;
        final reset = s.resetConversation().then((_) => resetDone = true);
        await Future<void>.delayed(Duration.zero);
        expect(resetDone, isFalse);

        gates[0].complete(validSurfaceResponse('s1'));
        await send1;
        while (gates.length < 2) {
          await Future<void>.delayed(Duration.zero);
        }
        gates[1].complete(validSurfaceResponse('s2'));
        await send2;
        await reset;

        expect(maxActive, 1);
        expect(s.conversationState.value.surfaces, isEmpty);
        expect(c.history, isEmpty);
      },
    );

    test(
      'reused surfaceId remaps to a fresh latest surface and prunes cap',
      () async {
        final (s, _) = makeSession(
          responses: [
            validSurfaceResponse('s1'),
            validSurfaceResponse('s2'),
            validSurfaceResponse('s1'),
          ],
        );
        await s.sendMessage('Turn 1');
        await s.sendMessage('Turn 2');
        await s.sendMessage('Turn 3');

        final surfaces = s.conversationState.value.surfaces;
        expect(surfaces, hasLength(3));
        expect(surfaces.first, 's1');
        expect(surfaces[1], 's2');
        expect(surfaces.last, startsWith('s1__'));
      },
    );

    test(
      'retryLast after degraded turn rolls back degraded surface and history',
      () async {
        final bad = invalidSurfaceResponse('s1');
        final (s, c) = makeSession(
          responses: [bad, bad, validSurfaceResponse('s2')],
        );
        await s.sendMessage('Berkeley to SFO');
        expect(s.conversationState.value.isDegraded, isTrue);
        expect(s.conversationState.value.surfaces, ['s1']);
        expect(c.history, hasLength(2));

        s.retryLast();
        for (var i = 0; i < 40 && s.conversationState.value.isDegraded; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        expect(s.conversationState.value.isDegraded, isFalse);
        expect(s.conversationState.value.surfaces, ['s2']);
        expect(c.history, hasLength(2));
      },
    );

    test('dispose mid-stream completes cleanly without throwing', () async {
      final gate = Completer<String>();
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) => ScriptedModelClient(
          systemPrompt: systemPrompt,
          onGenerate: (_, _) async* {
            yield await gate.future;
          },
        ),
      );
      final future = session.sendMessage('Mid-stream');
      await Future<void>.delayed(Duration.zero);
      session.dispose();
      gate.complete(validSurfaceResponse('s1'));
      await future;
    });

    testWidgets('prefixes button interaction events with time and context', (
      tester,
    ) async {
      final buttonSurface = a2uiResponse('main', const [
        {
          'id': 'root',
          'component': 'Button',
          'child': 'label',
          'action': {
            'event': {'name': 'refresh_departures'},
          },
        },
        {'id': 'label', 'component': 'Text', 'text': 'Refresh departures'},
      ]);
      final (s, c) = makeSession(
        currentTime: () => DateTime(2026, 6, 26, 21, 7),
        contextProvider: () => '  Nearby: Embarcadero\n ',
        responses: [buttonSurface, validSurfaceResponse('s2')],
      );

      unawaited(s.sendMessage('Show controls'));
      await pumpUntil(
        tester,
        () => s.conversationState.value.surfaces.contains('main'),
      );
      await pumpApp(tester, Surface(surfaceContext: s.contextFor('main')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await pumpUntil(tester, () => c.promptLog.length >= 2);
      expect(
        c.promptLog[1],
        startsWith(
          'Current time is 21:07. Context: Nearby: Embarcadero. Request: ',
        ),
      );
      expect(c.promptLog[1], contains('"name":"refresh_departures"'));
    });
  });

  group('parseA2uiResponse', () {
    test('accepts uppercase JSON fence and bare JSON arrays', () {
      const payload =
          '[{"version":"v0.9","createSurface":{"surfaceId":"s1",'
          '"catalogId":"$basicCatalogId","sendDataModel":true}},'
          '{"version":"v0.9","updateComponents":{"surfaceId":"s1",'
          '"components":[{"id":"root","component":"Text","text":"ok"}]}}]';
      final fenced = parseA2uiResponse('```JSON\n$payload\n```');
      expect(fenced.firstError, isNull);
      expect(fenced.messages, hasLength(2));

      final bare = parseA2uiResponse(payload);
      expect(bare.firstError, isNull);
      expect(bare.messages, hasLength(2));
    });

    test(
      'flags malformed or unclosed json fences without leaking raw JSON text',
      () {
        final malformed = parseA2uiResponse(
          '```json\n[{"version": "v0.9", bad}]\n```',
        );
        expect(malformed.firstError, isNotNull);
        expect(malformed.text, isEmpty);

        final unclosed = parseA2uiResponse(
          '```json\n[{"version":"v0.9","createSurface":{"surfaceId":"s1"',
        );
        expect(unclosed.firstError, isNotNull);
        expect(unclosed.text, isEmpty);

        final truncatedBare = parseA2uiResponse(
          '[{"version":"v0.9","createSurface":{"surfaceId":"s1"',
        );
        expect(truncatedBare.firstError, isNotNull);
        expect(truncatedBare.text, isEmpty);
      },
    );
  });
}

class _ConfigError implements ModelConfigurationException {
  const _ConfigError(this.message);
  @override
  final String message;
}
