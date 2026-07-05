import 'dart:convert';

import 'package:bayhop/explore/game_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists [GameProgressState] as a versioned JSON envelope in
/// [SharedPreferences].
class GameProgressStore {
  /// Creates a store, optionally overriding the preferences loader (for
  /// tests) or the storage key.
  GameProgressStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.key = defaultKey,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  /// The default `SharedPreferences` key used to store game progress.
  static const defaultKey = 'bayhop.game_progress.v1';
  static const _version = 1;

  final Future<SharedPreferences> Function() _preferencesLoader;

  /// The `SharedPreferences` key this store reads and writes.
  final String key;

  /// Loads the stored game progress, or null when absent, corrupt, or
  /// stored under an unsupported version.
  Future<GameProgressState?> load() async {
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

      return GameProgressState.fromJson(payload);
    } on FormatException {
      return null;
    }
  }

  /// Saves [state] as the versioned JSON envelope.
  Future<void> save(GameProgressState state) async {
    final preferences = await _preferencesLoader();
    final payload = {
      'version': _version,
      ...state.toJson(),
    };
    await preferences.setString(key, jsonEncode(payload));
  }

  /// Removes the stored game progress.
  Future<void> clear() async {
    final preferences = await _preferencesLoader();
    await preferences.remove(key);
  }
}
