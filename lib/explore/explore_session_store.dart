import 'dart:convert';

import 'package:bayhop/model/model_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A persisted Explore conversation associated with one city.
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

/// Persists the most recent Explore session as a versioned JSON envelope.
class ExploreSessionStore {
  ExploreSessionStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.key = defaultKey,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  static const defaultKey = 'bayhop.explore_session.v1';
  static const _version = 1;
  static const _maxHistoryMessages = 12;
  static const _maxPayloadChars = 150000;
  static const _maxAge = Duration(hours: 24);

  final Future<SharedPreferences> Function() _preferencesLoader;

  final String key;

  Future<StoredExploreSession?> load() async {
    final preferences = await _preferencesLoader();
    final raw = preferences.getString(key);
    if (raw == null || raw.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final payload = decoded.map(
        (key, value) => MapEntry(key.toString(), value),
      );
      if (payload['version'] != _version) return null;

      final cityKey = payload['cityKey'];
      if (cityKey is! String || cityKey.isEmpty) return null;

      final savedAtMillis = payload['savedAtMillis'];
      if (savedAtMillis is! int) return null;
      final savedAt = DateTime.fromMillisecondsSinceEpoch(savedAtMillis);
      if (DateTime.now().difference(savedAt) > _maxAge) return null;

      final history = <ModelMessage>[];
      final historyJson = payload['history'];
      if (historyJson is List) {
        for (final entry in historyJson) {
          if (entry is! Map) continue;
          final role = entry['role'];
          final text = entry['text'];
          if (role is! String || text is! String) continue;
          history.add(
            role == 'model'
                ? ModelMessage.model(text)
                : ModelMessage.user(text),
          );
        }
      }

      final latestRequest = payload['latestRequest'];
      return StoredExploreSession(
        cityKey: cityKey,
        latestRequest: latestRequest is String ? latestRequest : '',
        history: history,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> save(StoredExploreSession value) async {
    final historyStart = value.history.length > _maxHistoryMessages
        ? value.history.length - _maxHistoryMessages
        : 0;
    final history = value.history.skip(historyStart).map((message) {
      return {
        'role': message.role == MessageRole.model ? 'model' : 'user',
        'text': message.text,
      };
    }).toList();
    final payload = {
      'version': _version,
      'cityKey': value.cityKey,
      'latestRequest': value.latestRequest,
      'savedAtMillis': DateTime.now().millisecondsSinceEpoch,
      'history': history,
    };
    final encoded = jsonEncode(payload);
    if (encoded.length > _maxPayloadChars) return;

    final preferences = await _preferencesLoader();
    await preferences.setString(key, encoded);
  }

  Future<void> clear() async {
    final preferences = await _preferencesLoader();
    await preferences.remove(key);
  }
}
