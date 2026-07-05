import 'dart:convert';

import 'package:bayhop/explore/explore_city.dart';
import 'package:bayhop/explore/explore_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The persisted Explore-mode context: the selected city and preferences.
class StoredExploreContext {
  /// Creates a stored context.
  const StoredExploreContext({
    this.city,
    this.preferences = const ExplorePreferences(),
  });

  /// The selected city, or null if none has been chosen yet.
  final SelectedCity? city;

  /// The user's Explore preferences.
  final ExplorePreferences preferences;
}

/// Persists [StoredExploreContext] as a versioned JSON envelope in
/// [SharedPreferences].
class ExploreContextStore {
  /// Creates a store, optionally overriding the preferences loader (for
  /// tests) or the storage key.
  ExploreContextStore({
    Future<SharedPreferences> Function()? preferencesLoader,
    this.key = defaultKey,
  }) : _preferencesLoader = preferencesLoader ?? SharedPreferences.getInstance;

  /// The default `SharedPreferences` key used to store the context.
  static const defaultKey = 'bayhop.explore_context.v1';
  static const _version = 1;

  final Future<SharedPreferences> Function() _preferencesLoader;

  /// The `SharedPreferences` key this store reads and writes.
  final String key;

  /// Loads the stored context, or null when absent, corrupt, or stored under
  /// an unsupported version.
  Future<StoredExploreContext?> load() async {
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

      final cityJson = payload['city'];
      final city = cityJson is Map ? SelectedCity.tryParse(cityJson) : null;

      final preferencesJson = payload['preferences'];
      final storedPreferences = preferencesJson is Map
          ? ExplorePreferences.fromJson(
              preferencesJson.map(
                (key, value) => MapEntry(key.toString(), value),
              ),
            )
          : const ExplorePreferences();

      return StoredExploreContext(city: city, preferences: storedPreferences);
    } on FormatException {
      return null;
    }
  }

  /// Saves [value] as the versioned JSON envelope.
  Future<void> save(StoredExploreContext value) async {
    final preferences = await _preferencesLoader();
    final payload = {
      'version': _version,
      'city': value.city?.toJson(),
      'preferences': value.preferences.toJson(),
    };
    await preferences.setString(key, jsonEncode(payload));
  }

  /// Removes the stored context.
  Future<void> clear() async {
    final preferences = await _preferencesLoader();
    await preferences.remove(key);
  }
}
