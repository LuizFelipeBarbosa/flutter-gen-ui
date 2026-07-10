import 'dart:async';
import 'dart:convert';

import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('streams Mercury content deltas from Inception SSE events', () async {
    late String requestBody;
    final httpClient = MockClient((request) async {
      requestBody = request.body;

      expect(request.method, 'POST');
      expect(
        request.url.toString(),
        'https://api.inceptionlabs.ai/v1/chat/completions',
      );
      expect(request.headers['accept'], 'text/event-stream');
      expect(request.headers['authorization'], 'Bearer test-key');

      return http.Response(
        [
          'data: ${jsonEncode(_chunk('Hello '))}',
          '',
          'data: ${jsonEncode(_chunk('Mercury'))}',
          '',
          'data: [DONE]',
          '',
        ].join('\n'),
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });

    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      httpClient: httpClient,
    );
    addTearDown(client.dispose);

    final response = await client.sendMessage('Say hello.').join();

    expect(response, 'Hello Mercury');
    expect(
      requestBody,
      jsonEncode({
        'model': 'mercury-2',
        'messages': [
          {'role': 'system', 'content': 'System prompt'},
          {'role': 'user', 'content': 'Say hello.'},
        ],
        'max_tokens': 8192,
        'reasoning_effort': 'medium',
        'stream': true,
        'temperature': 0.75,
      }),
    );
  });

  test('honors an injected base URL', () async {
    final httpClient = MockClient((request) async {
      expect(
        request.url.toString(),
        'https://example.test/v9/chat/completions',
      );
      return http.Response('data: [DONE]\n\n', 200);
    });
    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      baseUrl: 'https://example.test/v9',
      httpClient: httpClient,
    );
    addTearDown(client.dispose);

    await client.sendMessage('Hello').join();
  });

  test('omits reasoning_effort when requested', () async {
    final httpClient = MockClient((request) async {
      final requestBody = jsonDecode(request.body) as Map<String, dynamic>;
      expect(requestBody, isNot(contains('reasoning_effort')));
      return http.Response('data: [DONE]\n\n', 200);
    });
    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      omitReasoningEffort: true,
      httpClient: httpClient,
    );
    addTearDown(client.dispose);

    await client.sendMessage('Hello').join();
  });

  group('dart-define parsing', () {
    test('parses valid numeric values', () {
      expect(InceptionModelClient.parseTemperature('0.25'), 0.25);
      expect(InceptionModelClient.parseMaxTokens('4096'), 4096);
    });

    test('falls back from malformed numeric values', () {
      expect(InceptionModelClient.parseTemperature('not-a-number'), 0.75);
      expect(InceptionModelClient.parseTemperature(''), 0.75);
      expect(InceptionModelClient.parseMaxTokens('not-a-number'), 8192);
      expect(InceptionModelClient.parseMaxTokens(''), 8192);
    });

    test('parses reasoning effort values and the omission sentinel', () {
      expect(
        InceptionModelClient.parseReasoningEffort('high'),
        InceptionReasoningEffort.high,
      );
      expect(InceptionModelClient.parseReasoningEffort('none'), isNull);
      expect(
        InceptionModelClient.parseReasoningEffort('unknown'),
        InceptionReasoningEffort.medium,
      );
    });
  });

  test('reports missing API key before making a request', () async {
    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: '',
      httpClient: MockClient((_) async => http.Response('', 500)),
    );
    addTearDown(client.dispose);

    await expectLater(
      client.sendMessage('Hello'),
      emitsError(isA<InceptionConfigurationException>()),
    );
  });

  test('times out when the connection never responds', () async {
    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      connectTimeout: const Duration(milliseconds: 50),
      httpClient: MockClient.streaming((request, bodyStream) {
        return Completer<http.StreamedResponse>().future;
      }),
    );
    addTearDown(client.dispose);

    await expectLater(
      client.sendMessage('Hello'),
      emitsError(isA<TimeoutException>()),
    );
  });

  test('times out when the SSE stream stalls mid-response', () async {
    final stalled = StreamController<List<int>>();
    addTearDown(stalled.close);

    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      idleTimeout: const Duration(milliseconds: 50),
      httpClient: MockClient.streaming((request, bodyStream) async {
        return http.StreamedResponse(stalled.stream, 200);
      }),
    );
    addTearDown(client.dispose);

    await expectLater(
      client.sendMessage('Hello'),
      emitsError(isA<TimeoutException>()),
    );
  });

  test(
    'throws a truncation error when Mercury stops at the token limit',
    () async {
      final httpClient = MockClient((request) async {
        return http.Response(
          [
            'data: ${jsonEncode(_chunk('Partial'))}',
            '',
            'data: ${jsonEncode(_finishChunk('length'))}',
            '',
            'data: [DONE]',
            '',
          ].join('\n'),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final client = InceptionModelClient(
        systemPrompt: 'System prompt',
        apiKey: 'test-key',
        httpClient: httpClient,
      );
      addTearDown(client.dispose);

      await expectLater(
        client.sendMessage('Hello'),
        emitsInOrder([
          'Partial',
          emitsError(isA<ModelResponseTruncatedException>()),
        ]),
      );
    },
  );

  test('completes normally when Mercury stops naturally', () async {
    final httpClient = MockClient((request) async {
      return http.Response(
        [
          'data: ${jsonEncode(_chunk('Done'))}',
          '',
          'data: ${jsonEncode(_finishChunk('stop'))}',
          '',
          'data: [DONE]',
          '',
        ].join('\n'),
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });

    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: 'test-key',
      httpClient: httpClient,
    );
    addTearDown(client.dispose);

    expect(await client.sendMessage('Hello').join(), 'Done');
  });

  group('history windowing', () {
    Map<String, dynamic> reply(String content) => {
      'choices': [
        {
          'delta': {'content': content},
          'finish_reason': 'stop',
        },
      ],
    };

    test('sends every history message when shorter than the window', () async {
      late Map<String, dynamic> requestBody;
      final httpClient = MockClient((request) async {
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          ['data: ${jsonEncode(reply('ok'))}', '', 'data: [DONE]', ''].join(
            '\n',
          ),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final client = InceptionModelClient(
        systemPrompt: 'System prompt',
        apiKey: 'test-key',
        httpClient: httpClient,
      );
      addTearDown(client.dispose);

      await client.sendMessage('Turn 1').join();
      await client.sendMessage('Turn 2').join();

      expect(requestBody['messages'], [
        {'role': 'system', 'content': 'System prompt'},
        {'role': 'user', 'content': 'Turn 1'},
        {'role': 'assistant', 'content': 'ok'},
        {'role': 'user', 'content': 'Turn 2'},
      ]);
    });

    test(
      'caps and aligns the window when history exceeds the max',
      () async {
        late Map<String, dynamic> requestBody;
        final httpClient = MockClient((request) async {
          requestBody = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            ['data: ${jsonEncode(reply('ok'))}', '', 'data: [DONE]', ''].join(
              '\n',
            ),
            200,
            headers: {'content-type': 'text/event-stream'},
          );
        });

        final client = InceptionModelClient(
          systemPrompt: 'System prompt',
          apiKey: 'test-key',
          httpClient: httpClient,
          historyWindowMaxMessages: 4,
        );
        addTearDown(client.dispose);

        for (var turn = 1; turn <= 5; turn++) {
          await client.sendMessage('Turn $turn').join();
        }

        final messages = requestBody['messages'] as List<dynamic>;
        expect(messages.first, {'role': 'system', 'content': 'System prompt'});
        expect(messages.length, lessThanOrEqualTo(1 + 4));
        expect(messages[1], containsPair('role', 'user'));
        expect(messages.last, {'role': 'user', 'content': 'Turn 5'});
      },
    );

    test('does not mutate the in-memory history list', () async {
      final httpClient = MockClient((request) async {
        return http.Response(
          ['data: ${jsonEncode(reply('ok'))}', '', 'data: [DONE]', ''].join(
            '\n',
          ),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final client = InceptionModelClient(
        systemPrompt: 'System prompt',
        apiKey: 'test-key',
        httpClient: httpClient,
        historyWindowMaxMessages: 2,
      );
      addTearDown(client.dispose);

      for (var turn = 1; turn <= 4; turn++) {
        await client.sendMessage('Turn $turn').join();
      }

      expect(client.history.length, 8);
    });

    test('honors a custom historyWindowMaxMessages value', () async {
      late Map<String, dynamic> requestBody;
      final httpClient = MockClient((request) async {
        requestBody = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          ['data: ${jsonEncode(reply('ok'))}', '', 'data: [DONE]', ''].join(
            '\n',
          ),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      });

      final client = InceptionModelClient(
        systemPrompt: 'System prompt',
        apiKey: 'test-key',
        httpClient: httpClient,
        historyWindowMaxMessages: 2,
      );
      addTearDown(client.dispose);

      for (var turn = 1; turn <= 4; turn++) {
        await client.sendMessage('Turn $turn').join();
      }

      final messages = requestBody['messages'] as List<dynamic>;
      // System prompt + at most 2 windowed history messages.
      expect(messages.length, lessThanOrEqualTo(1 + 2));
      expect(messages.last, {'role': 'user', 'content': 'Turn 4'});
    });

    test('windowedHistory keeps history unchanged when within the max', () {
      final history = [
        const ModelMessage.user('a'),
        const ModelMessage.model('b'),
        const ModelMessage.user('c'),
      ];

      expect(
        InceptionModelClient.windowedHistory(history, 5),
        same(history),
      );
    });

    test(
      'windowedHistory drops leading model turns so the window starts '
      'with a user message',
      () {
        final history = [
          const ModelMessage.user('t1'),
          const ModelMessage.model('r1'),
          const ModelMessage.user('t2'),
          const ModelMessage.model('r2'),
          const ModelMessage.user('t3'),
        ];

        // Window of 4 raw-slices to [model(r1), user(t2), model(r2),
        // user(t3)]; the leading model turn must be dropped.
        final windowed = InceptionModelClient.windowedHistory(history, 4);

        expect(windowed.first.role, MessageRole.user);
        expect(windowed.last.text, 't3');
      },
    );
  });
}

Map<String, dynamic> _finishChunk(String reason) => {
  'choices': [
    {
      'delta': <String, dynamic>{},
      'finish_reason': reason,
    },
  ],
};

Map<String, dynamic> _chunk(String content) => {
  'choices': [
    {
      'delta': {'content': content},
    },
  ],
};
