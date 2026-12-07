/// Keyed async cache with TTL, LRU eviction, and in-flight deduplication.
class KeyedAsyncCache<V> {
  KeyedAsyncCache({this.ttl, this.maxEntries = 128, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final Duration? ttl;
  final int maxEntries;
  final DateTime Function() _now;
  final _entries = <String, _CacheEntry<V>>{};

  Future<V> fetch(String key, Future<V> Function() fetcher) {
    final existing = _entries[key];
    if (existing != null) {
      if (existing.isPending) return existing.pending!;
      if (!_isExpired(existing)) {
        _entries
          ..remove(key)
          ..[key] = existing;
        return Future.value(existing.value as V);
      }
    }
    return _load(key, fetcher);
  }

  V? peek(String key) {
    final entry = _entries[key];
    if (entry == null || entry.isPending || _isExpired(entry)) return null;
    return entry.value;
  }

  void invalidate(String key) => _entries.remove(key);

  void clear() => _entries.clear();

  Future<V> _load(String key, Future<V> Function() fetcher) {
    late final _CacheEntry<V> entry;
    final future = Future.sync(fetcher).then<V>(
      (value) {
        if (identical(_entries[key], entry)) {
          _entries
            ..remove(key)
            ..[key] = _CacheEntry<V>.value(value, _now());
          _evictIfNeeded();
        }
        return value;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_entries[key], entry)) _entries.remove(key);
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    entry = _CacheEntry<V>.pending(future);
    _entries[key] = entry;
    return future;
  }

  bool _isExpired(_CacheEntry<V> entry) {
    final ttl = this.ttl;
    final insertedAt = entry.insertedAt;
    return ttl != null &&
        insertedAt != null &&
        _now().difference(insertedAt) >= ttl;
  }

  void _evictIfNeeded() {
    if (_entries.length <= maxEntries) return;
    _entries.removeWhere((_, e) => !e.isPending && _isExpired(e));
    while (_entries.length > maxEntries) {
      String? victim;
      for (final entry in _entries.entries) {
        if (!entry.value.isPending) {
          victim = entry.key;
          break;
        }
      }
      if (victim == null) break;
      _entries.remove(victim);
    }
  }
}

class _CacheEntry<V> {
  _CacheEntry.pending(this.pending) : value = null, insertedAt = null;
  _CacheEntry.value(V this.value, DateTime this.insertedAt) : pending = null;

  final Future<V>? pending;
  final V? value;
  final DateTime? insertedAt;

  bool get isPending => pending != null;
}
