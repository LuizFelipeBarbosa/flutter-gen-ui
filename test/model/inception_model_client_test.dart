import 'dart:async';
import 'dart:convert';

import 'package:bayhop/model/inception_model_client.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  String sse(List<Object> events) => [
    for (final e in events) ...['data: ${e is String ? e : jsonEncode(e)}', ''],
    'data: [DONE]',
    '',
  ].join('\n');

  Map<String, dynamic> delta(String content, {String? finish}) => {
    'choices': [
      {
        'delta': content.isEmpty ? <String, dynamic>{} : {'content': content},
        'finish_reason': ?finish,
      },
    ],
  };

  InceptionModelClient makeClient(
    http.Client httpClient, {
    String apiKey = 'test-key',
    String? baseUrl,
    bool omitReasoningEffort = false,
    Duration? connectTimeout,
    Duration? idleTimeout,
    int? historyWindowMaxMessages,
  }) {
    final client = InceptionModelClient(
      systemPrompt: 'System prompt',
      apiKey: apiKey,
      baseUrl: baseUrl,
      omitReasoningEffort: omitReasoningEffort,
      connectTimeout: connectTimeout ?? const Duration(seconds: 15),
      idleTimeout: idleTimeout ?? const Duration(seconds: 45),
      historyWindowMaxMessages: historyWindowMaxMessages ?? 12,
      httpClient: httpClient,
    );
    addTearDown(client.dispose);
    return client;
  }

  test('streams content deltas and sends expected payload', () async {
    late String body;
    final client = makeClient(
      MockClient((req) async {
        body = req.body;
        expect(req.method, 'POST');
        expect(
          req.url.toString(),
          'https://api.inceptionlabs.ai/v1/chat/completions',
        );
        expect(req.headers['accept'], 'text/event-stream');
        expect(req.headers['authorization'], 'Bearer test-key');
        return http.Response(
          sse([delta('Hello '), delta('Mercury', finish: 'stop')]),
          200,
          headers: {'content-type': 'text/event-stream'},
        );
      }),
    );

    expect(await client.sendMessage('Say hello.').join(), 'Hello Mercury');
    expect(jsonDecode(body), {
      'model': 'mercury-3',
      'messages': [
        {'role': 'system', 'content': 'System prompt'},
        {'role': 'user', 'content': 'Say hello.'},
      ],
      'max_tokens': 8192,
      'reasoning_effort': 'medium',
      'stream': true,
      'temperature': 0.75,
    });
  });

  test(
    'honors custom base URL with trailing slash and omitReasoningEffort',
    () async {
      final client = makeClient(
        MockClient((req) async {
          expect(
            req.url.toString(),
            'https://example.test/v9/chat/completions',
          );
          expect(jsonDecode(req.body), isNot(contains('reasoning_effort')));
          return http.Response('data: [DONE]\n\n', 200);
        }),
        baseUrl: 'https://example.test/v9/',
        omitReasoningEffort: true,
      );
      await client.sendMessage('Hello').join();
    },
  );

  test('parses dart-define overrides with safe fallbacks', () {
    expect(InceptionModelClient.parseTemperature('0.25'), 0.25);
    expect(InceptionModelClient.parseTemperature('bad'), 0.75);
    expect(InceptionModelClient.parseTemperature(''), 0.75);
    expect(InceptionModelClient.parseMaxTokens('4096'), 4096);
    expect(InceptionModelClient.parseMaxTokens('bad'), 8192);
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

  test(
    'reports missing API key, timeouts, truncation, and in-band SSE errors',
    () async {
      final noKey = makeClient(
        MockClient((_) async => http.Response('', 500)),
        apiKey: '',
      );
      await expectLater(
        noKey.sendMessage('Hi'),
        emitsError(isA<InceptionConfigurationException>()),
      );

      final connectTimeout = makeClient(
        MockClient.streaming(
          (_, _) => Completer<http.StreamedResponse>().future,
        ),
        connectTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        connectTimeout.sendMessage('Hi'),
        emitsError(isA<TimeoutException>()),
      );

      final stalled = StreamController<List<int>>();
      addTearDown(stalled.close);
      final idleTimeout = makeClient(
        MockClient.streaming(
          (_, _) async => http.StreamedResponse(stalled.stream, 200),
        ),
        idleTimeout: const Duration(milliseconds: 50),
      );
      await expectLater(
        idleTimeout.sendMessage('Hi'),
        emitsError(isA<TimeoutException>()),
      );

      final truncated = makeClient(
        MockClient(
          (_) async => http.Response(
            sse([delta('Partial'), delta('', finish: 'length')]),
            200,
          ),
        ),
      );
      await expectLater(
        truncated.sendMessage('Hi'),
        emitsInOrder([
          'Partial',
          emitsError(isA<ModelResponseTruncatedException>()),
        ]),
      );

      final inBandErr = makeClient(
        MockClient(
          (_) async => http.Response(
            sse([
              123, // non-map JSON ignored safely
              {
                'error': {'message': 'upstream overloaded'},
              },
            ]),
            200,
          ),
        ),
      );
      await expectLater(
        inBandErr.sendMessage('Hi'),
        emitsError(
          isA<InceptionApiException>().having(
            (e) => e.message,
            'message',
            contains('upstream overloaded'),
          ),
        ),
      );

      final stringErr = makeClient(
        MockClient(
          (_) async => http.Response(
            sse([
              {'error': 'rate limited'},
            ]),
            200,
          ),
        ),
      );
      await expectLater(
        stringErr.sendMessage('Hi'),
        emitsError(
          isA<InceptionApiException>().having(
            (e) => e.message,
            'message',
            contains('rate limited'),
          ),
        ),
      );

      final redirectErr = makeClient(
        MockClient((_) async => http.Response('Redirected', 302)),
      );
      await expectLater(
        redirectErr.sendMessage('Hi'),
        emitsError(
          isA<InceptionApiException>().having(
            (e) => e.statusCode,
            'status',
            302,
          ),
        ),
      );
    },
  );

  test('does not close an injected httpClient on dispose', () {
    var closed = false;
    final injected = _TrackingClient(() => closed = true);
    InceptionModelClient(
      systemPrompt: 's',
      apiKey: 'k',
      httpClient: injected,
    ).dispose();
    expect(closed, isFalse);
  });

  test(
    'windows long history on user boundaries without mutating memory',
    () async {
      late Map<String, dynamic> body;
      final client = makeClient(
        MockClient((req) async {
          body = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(sse([delta('ok', finish: 'stop')]), 200);
        }),
        historyWindowMaxMessages: 4,
      );

      for (var i = 1; i <= 5; i++) {
        await client.sendMessage('Turn $i').join();
      }
      final messages = body['messages'] as List<dynamic>;
      expect(messages.first, {'role': 'system', 'content': 'System prompt'});
      expect(messages.length, lessThanOrEqualTo(5));
      expect(messages[1], containsPair('role', 'user'));
      expect(messages.last, {'role': 'user', 'content': 'Turn 5'});
      expect(client.history, hasLength(10));

      final short = [
        const ModelMessage.user('a'),
        const ModelMessage.model('b'),
      ];
      expect(InceptionModelClient.windowedHistory(short, 5), same(short));

      final aligned = InceptionModelClient.windowedHistory(const [
        ModelMessage.user('t1'),
        ModelMessage.model('r1'),
        ModelMessage.user('t2'),
        ModelMessage.model('r2'),
        ModelMessage.user('t3'),
      ], 4);
      expect(aligned.first.role, MessageRole.user);
      expect(aligned.last.text, 't3');
    },
  );
}

class _TrackingClient extends http.BaseClient {
  _TrackingClient(this.onClose);
  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      throw UnimplementedError();

  @override
  void close() => onClose();
}
