import 'dart:convert';

import 'package:bayhop/explore/explore_session_store.dart';
import 'package:bayhop/model/model_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ExploreSessionStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('round-trips a stored session', () async {
      final store = ExploreSessionStore();
      await store.save(
        const StoredExploreSession(
          cityKey: 'Oakland|37.804|-122.271',
          latestRequest: 'Find dinner nearby',
          history: [
            ModelMessage.user('user prompt'),
            ModelMessage.model('model response'),
          ],
        ),
      );

      final loaded = await store.load();

      expect(loaded, isNotNull);
      expect(loaded!.cityKey, 'Oakland|37.804|-122.271');
      expect(loaded.latestRequest, 'Find dinner nearby');
      expect(
        loaded.history.map((message) => (message.role, message.text)),
        [
          (MessageRole.user, 'user prompt'),
          (MessageRole.model, 'model response'),
        ],
      );
    });

    test('returns null for an unsupported payload version', () async {
      SharedPreferences.setMockInitialValues({
        ExploreSessionStore.defaultKey: jsonEncode({
          'version': 99,
          'cityKey': 'Oakland|37.804|-122.271',
          'savedAtMillis': DateTime.now().millisecondsSinceEpoch,
        }),
      });

      expect(await ExploreSessionStore().load(), isNull);
    });

    test('returns null for corrupt stored data', () async {
      SharedPreferences.setMockInitialValues({
        ExploreSessionStore.defaultKey: 'not json',
      });

      expect(await ExploreSessionStore().load(), isNull);
    });

    test('returns null for a session older than 24 hours', () async {
      final staleTime = DateTime.now()
          .subtract(const Duration(hours: 24, minutes: 1))
          .millisecondsSinceEpoch;
      SharedPreferences.setMockInitialValues({
        ExploreSessionStore.defaultKey: jsonEncode({
          'version': 1,
          'cityKey': 'Oakland|37.804|-122.271',
          'latestRequest': 'Old request',
          'savedAtMillis': staleTime,
          'history': <Object?>[],
        }),
      });

      expect(await ExploreSessionStore().load(), isNull);
    });

    test('keeps only the trailing 12 history messages', () async {
      final history = List.generate(
        15,
        (index) => ModelMessage.user('message-$index'),
      );
      final store = ExploreSessionStore();

      await store.save(
        StoredExploreSession(
          cityKey: 'Oakland|37.804|-122.271',
          latestRequest: 'Latest request',
          history: history,
        ),
      );
      final loaded = await store.load();

      expect(loaded, isNotNull);
      expect(loaded!.history, hasLength(12));
      expect(
        loaded.history.map((message) => message.text),
        List.generate(12, (index) => 'message-${index + 3}'),
      );
    });

    test('skips an oversized payload', () async {
      final store = ExploreSessionStore();

      await store.save(
        StoredExploreSession(
          cityKey: 'Oakland|37.804|-122.271',
          latestRequest: 'Huge request',
          history: [ModelMessage.model('x' * 160000)],
        ),
      );

      expect(await store.load(), isNull);
    });
  });
}
