import 'dart:convert';

import 'package:bayhop/util/json.dart' as json_util;
import 'package:shared_preferences/shared_preferences.dart';

typedef SharedPreferencesLoader = Future<SharedPreferences> Function();

/// Versioned JSON envelope persistence over [SharedPreferences].
///
/// Corrupt or unreadable payloads are removed automatically instead of
/// wedging future reads.
class VersionedJsonStore<T> {
  VersionedJsonStore({
    required this.storageKey,
    required this.decode,
    required this.encode,
    this.version = 1,
    SharedPreferencesLoader? preferencesLoader,
  }) : _loadPrefs = preferencesLoader ?? SharedPreferences.getInstance;

  final String storageKey;
  final int version;
  final T? Function(json_util.JsonObject json) decode;
  final json_util.JsonObject? Function(T value) encode;
  final SharedPreferencesLoader _loadPrefs;

  Future<T?> load() async {
    final prefs = await _loadPrefs();
    try {
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        await prefs.remove(storageKey);
        return null;
      }
      final envelope = json_util.map(decoded);
      if (envelope['version'] != version) return null;
      final value = decode(envelope);
      if (value == null) await prefs.remove(storageKey);
      return value;
    } on Object {
      await prefs.remove(storageKey);
      return null;
    }
  }

  Future<void> save(T value, {int? maxPayloadChars}) async {
    final prefs = await _loadPrefs();
    final payload = encode(value);
    if (payload == null) {
      await prefs.remove(storageKey);
      return;
    }
    final encoded = jsonEncode({...payload, 'version': version});
    if (maxPayloadChars != null && encoded.length > maxPayloadChars) {
      await prefs.remove(storageKey);
      return;
    }
    await prefs.setString(storageKey, encoded);
  }

  Future<void> clear() async {
    final prefs = await _loadPrefs();
    await prefs.remove(storageKey);
  }
}
