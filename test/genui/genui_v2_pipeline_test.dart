import 'dart:async';
import 'dart:convert';

import 'package:bayhop/a2ui_response_parser.dart';
import 'package:bayhop/conversation.dart';
import 'package:bayhop/genui_tools.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/places/place_result.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:genui/genui.dart';

import '../support/fakes.dart';

void main() {
  group('IncrementalA2uiParser', () {
    test('extracts createSurface and partial components in array stream', () {
      final parser = IncrementalA2uiParser();

      final c1 = parser.addChunk(
        '```json\n[{"version":"v0.9","createSurface":{"surfaceId":"s1", '
        '"catalogId":"$basicCatalogId","sendDataModel":true}},',
      );
      expect(c1, hasLength(1));
      expect(c1.single, isA<CreateSurface>());

      final c2 = parser.addChunk(
        '{"version":"v0.9","updateComponents":{"surfaceId":"s1","components":['
        ' {"id":"root","component":"Column","children":["a","b"]}, '
        '{"id":"a","component":"Text","text":"First card"},',
      );
      expect(c2, hasLength(1));
      final u1 = c2.single as UpdateComponents;
      expect(u1.components.map((c) => c.id), unorderedEquals(['root', 'a']));

      final c3 = parser.addChunk(
        '{"id":"b","component":"Text","text":"Second card"}]}}]\n```',
      );
      expect(c3, hasLength(1));
      final u2 = c3.single as UpdateComponents;
      expect(
        u2.components.map((c) => c.id),
        unorderedEquals(['root', 'a', 'b']),
      );
    });
  });

  group('GenUiSession v2 capabilities', () {
    test(
      'supports in-place patching, DataModel updates, and rollback',
      () async {
        final initial =
            '```json\n${jsonEncode([
              {
                'version': 'v0.9',
                'createSurface': {
                  'surfaceId': 's1',
                  'catalogId': basicCatalogId,
                  'sendDataModel': true,
                },
              },
              {
                'version': 'v0.9',
                'updateComponents': {
                  'surfaceId': 's1',
                  'components': [
                    {'id': 'root', 'component': 'Text', 'text': 'Original'},
                  ],
                },
              },
              {
                'version': 'v0.9',
                'updateDataModel': {
                  'surfaceId': 's1',
                  'path': '/budget',
                  'value': 'medium',
                },
              },
            ])}\n```';

        final validPatch =
            '```json\n${jsonEncode([
              {
                'version': 'v0.9',
                'updateComponents': {
                  'surfaceId': 's1',
                  'components': [
                    {
                      'id': 'root',
                      'component': 'Text',
                      'text': 'Patched cheaper',
                    },
                  ],
                },
              },
              {
                'version': 'v0.9',
                'updateDataModel': {
                  'surfaceId': 's1',
                  'path': '/budget',
                  'value': 'low',
                },
              },
            ])}\n```';

        final brokenPatch =
            '```json\n${jsonEncode([
              {
                'version': 'v0.9',
                'updateComponents': {
                  'surfaceId': 's1',
                  'components': [
                    {'id': 'root', 'component': 'NotARealWidget'},
                  ],
                },
              },
              {
                'version': 'v0.9',
                'updateDataModel': {
                  'surfaceId': 's1',
                  'path': '/budget',
                  'value': 'corrupted',
                },
              },
            ])}\n```';

        late ScriptedModelClient client;
        final session = GenUiSession(
          maxAttemptsPerTurn: 1,
          modelClientBuilder: ({required systemPrompt}) =>
              client = ScriptedModelClient(
                systemPrompt: systemPrompt,
                responses: [initial, validPatch, brokenPatch],
              ),
        );
        addTearDown(session.dispose);

        await session.sendMessage('Start');
        expect(session.conversationState.value.surfaces, ['s1']);
        final dm = session.contextFor('s1').dataModel;
        expect(dm.getValue<Object?>(DataPath('/budget')), 'medium');

        // In-place patch updates existing s1 without creating a second surface.
        await session.sendMessage('Make it cheaper');
        expect(client.promptLog[1], contains('Active surface: s1'));
        expect(session.conversationState.value.surfaces, ['s1']);
        expect(
          session
              .contextFor('s1')
              .definition
              .value!
              .components['root']!
              .properties['text'],
          'Patched cheaper',
        );
        expect(dm.getValue<Object?>(DataPath('/budget')), 'low');

        // Broken in-place patch rolls back BOTH components and DataModel.
        await session.sendMessage('Break it');
        expect(
          session
              .contextFor('s1')
              .definition
              .value!
              .components['root']!
              .properties['text'],
          'Patched cheaper',
        );
        expect(dm.getValue<Object?>(DataPath('/budget')), 'low');
      },
    );

    test('streams progressive surface state before completion', () async {
      final chunk2Gate = Completer<void>();
      final sawStreamingSurface = Completer<void>();
      final session = GenUiSession(
        modelClientBuilder: ({required systemPrompt}) => ScriptedModelClient(
          systemPrompt: systemPrompt,
          onGenerate: (_, _) async* {
            yield '```json\n[{"version":"v0.9","createSurface": '
                '{"surfaceId":"s1","catalogId":"$basicCatalogId", '
                '"sendDataModel":true}},{"version":"v0.9","updateComponents": '
                '{"surfaceId":"s1","components":[{"id":"root","component": '
                '"Column","children":["a","b"]},{"id":"a","component":"Text", '
                '"text":"Live card 1"},';
            await chunk2Gate.future;
            yield '{"id":"b","component":"Text","text":"Live card 2"}]}}]\n```';
          },
        ),
      );
      addTearDown(session.dispose);

      session.conversationState.addListener(() {
        final st = session.conversationState.value;
        if (st.isWaiting &&
            st.isStreamingSurface &&
            !sawStreamingSurface.isCompleted) {
          sawStreamingSurface.complete();
        }
      });

      final turn = session.sendMessage('Stream test');
      await sawStreamingSurface.future.timeout(const Duration(seconds: 2));
      expect(session.conversationState.value.surfaces, ['s1']);
      expect(session.conversationState.value.isStreamingSurface, isTrue);

      chunk2Gate.complete();
      await turn;
      expect(session.conversationState.value.isWaiting, isFalse);
      expect(session.conversationState.value.isStreamingSurface, isFalse);
      expect(
        session.contextFor('s1').definition.value!.components.keys,
        containsAll(['root', 'a', 'b']),
      );
    });

    test('executes grounding tools in parallel and returns results', () async {
      final places = FakePlacesClient(
        results: const [
          PlaceResult(
            id: 'p1',
            displayName: 'Fabrica Coffee Roasters',
            rating: 4.7,
            openNow: true,
            latitude: 38.716,
            longitude: -9.142,
          ),
        ],
      );
      final departures = FakeLiveDeparturesClient();
      addTearDown(() {
        places.close();
        departures.close();
      });

      final recordedRounds = <List<ModelToolRound>>[];
      final seenStatuses = <String>[];
      final session = GenUiSession(
        tools: buildBayHopGenUiTools(
          placesClient: places,
          liveDeparturesClient: departures,
        ),
        modelClientBuilder: ({required systemPrompt}) => _ToolAwareFakeClient(
          systemPrompt: systemPrompt,
          onTurn: (tools, rounds) async* {
            recordedRounds.add(List.of(rounds));
            if (rounds.isEmpty) {
              expect(tools.map((t) => t.name), contains('search_places'));
              yield const ModelToolCallsRequested([
                ModelToolCall(
                  id: 'call_1',
                  name: 'search_places',
                  arguments: '{"query":"coffee Lisbon"}',
                ),
                ModelToolCall(
                  id: 'call_2',
                  name: 'get_live_departures',
                  arguments: '{"source":"bart","stationAbbr":"EMBR"}',
                ),
              ]);
              return;
            }
            yield ModelTextDelta(validSurfaceResponse('grounded-1'));
          },
        ),
      );
      addTearDown(session.dispose);

      session.conversationState.addListener(() {
        if (session.conversationState.value.statusMessage case final m?) {
          seenStatuses.add(m);
        }
      });

      await session.sendMessage('Coffee near me');
      expect(session.conversationState.value.surfaces, ['grounded-1']);
      expect(places.queries, ['coffee Lisbon']);
      expect(recordedRounds, hasLength(2));
      expect(recordedRounds[1].single.results, hasLength(2));
      expect(
        recordedRounds[1].single.results.first.content,
        contains('Fabrica Coffee Roasters'),
      );
      expect(seenStatuses, anyElement(contains('Searching')));
    });
  });
}

class _ToolAwareFakeClient extends ModelClient {
  _ToolAwareFakeClient({required super.systemPrompt, required this.onTurn});

  final Stream<ModelStreamEvent> Function(
    List<ModelToolDefinition> tools,
    List<ModelToolRound> rounds,
  )
  onTurn;

  @override
  Stream<ModelStreamEvent> generateTurn({
    List<ModelToolDefinition> tools = const [],
    List<ModelToolRound> toolRounds = const [],
  }) => onTurn(tools, toolRounds);

  @override
  Stream<String> generateResponse() => const Stream.empty();
}
