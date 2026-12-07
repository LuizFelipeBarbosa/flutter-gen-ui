import 'package:bayhop/model/model_client.dart';
import 'package:bayhop/util/json.dart' as json_util;
import 'package:bayhop/util/versioned_json_store.dart';

class StoredExploreSession {
  const StoredExploreSession({
    required this.cityKey,
    required this.latestRequest,
    required this.history,
  });

  final String cityKey;
  final String latestRequest;
  final List<ModelMessage> history;
}

class ExploreSessionStore {
  ExploreSessionStore({
    SharedPreferencesLoader? preferencesLoader,
    this.key = defaultKey,
  }) : _store = VersionedJsonStore(
         storageKey: key,
         preferencesLoader: preferencesLoader,
         decode: _decode,
         encode: _encode,
       );

  static const defaultKey = 'bayhop.explore_session.v1';
  static const _maxHistoryMessages = 12;
  static const _maxPayloadChars = 150000;
  static const _maxAge = Duration(hours: 24);

  final String key;
  final VersionedJsonStore<StoredExploreSession> _store;

  Future<StoredExploreSession?> load() => _store.load();

  Future<void> save(StoredExploreSession value) =>
      _store.save(value, maxPayloadChars: _maxPayloadChars);

  Future<void> clear() => _store.clear();

  static StoredExploreSession? _decode(json_util.JsonObject payload) {
    final cityKey = json_util.nullableString(payload['cityKey']);
    final savedAtMillis = payload['savedAtMillis'];
    if (cityKey == null || savedAtMillis is! int) return null;
    final savedAt = DateTime.fromMillisecondsSinceEpoch(savedAtMillis);
    if (DateTime.now().difference(savedAt) > _maxAge) return null;

    final history = <ModelMessage>[];
    for (final entry in json_util.strictMapList(payload['history'])) {
      final role = entry['role'];
      final text = entry['text'];
      if (role is! String || text is! String) continue;
      history.add(
        role == 'model' ? ModelMessage.model(text) : ModelMessage.user(text),
      );
    }
    return StoredExploreSession(
      cityKey: cityKey,
      latestRequest: payload['latestRequest'] is String
          ? payload['latestRequest']! as String
          : '',
      history: history,
    );
  }

  static json_util.JsonObject _encode(StoredExploreSession value) {
    var start = value.history.length > _maxHistoryMessages
        ? value.history.length - _maxHistoryMessages
        : 0;
    if (start > 0) {
      while (start < value.history.length &&
          value.history[start].role == MessageRole.model) {
        start++;
      }
    }
    return {
      'cityKey': value.cityKey,
      'latestRequest': value.latestRequest,
      'savedAtMillis': DateTime.now().millisecondsSinceEpoch,
      'history': [
        for (final m in value.history.skip(start))
          {
            'role': m.role == MessageRole.model ? 'model' : 'user',
            'text': m.text,
          },
      ],
    };
  }
}
