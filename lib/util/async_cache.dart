/// A keyed cache for async lookups with TTL, LRU eviction, and in-flight
/// request de-duplication.
///
/// Concurrent [fetch] calls for the same key while a lookup is already in
/// flight share the single pending result instead of invoking `fetcher`
/// more than once. A failed fetch propagates its error to every waiter and
/// leaves nothing cached, so the next [fetch] call retries from scratch.
/// Cached values older than [ttl] are treated as misses and refetched;
/// `ttl: null` means entries never expire. Once more than [maxEntries] are
/// cached, the least-recently-used one is evicted — a cache hit refreshes
/// an entry's recency, but [peek] does not.
class KeyedAsyncCache<V> {
  KeyedAsyncCache({this.ttl, this.maxEntries = 128, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  /// How long a cached value stays fresh. `null` means entries never
  /// expire.
  final Duration? ttl;

  /// The number of entries kept before the least-recently-used one is
  /// evicted.
  final int maxEntries;

  final DateTime Function() _now;

  /// Insertion order doubles as recency order: touching an entry removes
  /// and reinserts it so the least-recently-used entry is always first.
  final _entries = <String, _CacheEntry<V>>{};

  /// Returns the cached value for [key], calling [fetcher] on a miss
  /// (absent, expired, or invalidated) and caching its result.
  ///
  /// Calls that arrive while a [fetcher] is already running for [key]
  /// share its pending result rather than starting a second one. If
  /// [fetcher] throws, the error is rethrown to every waiter and nothing
  /// is cached.
  Future<V> fetch(String key, Future<V> Function() fetcher) {
    final existing = _entries[key];
    if (existing != null) {
      if (existing.isPending) return existing.pending!;
      if (!_isExpired(existing)) {
        _touch(key, existing);
        return Future.value(existing.value as V);
      }
    }
    return _load(key, fetcher);
  }

  /// The cached value for [key], or null if there is none, it is
  /// expired, or a fetch is still in flight. Never fetches and never
  /// updates recency.
  V? peek(String key) {
    final entry = _entries[key];
    if (entry == null || entry.isPending || _isExpired(entry)) return null;
    return entry.value;
  }

  /// Removes [key]'s cached entry, if any.
  void invalidate(String key) => _entries.remove(key);

  /// Removes every cached entry.
  void clear() => _entries.clear();

  Future<V> _load(String key, Future<V> Function() fetcher) {
    late final _CacheEntry<V> entry;
    final future = Future.sync(fetcher).then<V>(
      (value) {
        // Only cache the result if this entry is still the current one for
        // [key] — it may have been invalidated, cleared, or superseded
        // while the fetch was in flight.
        if (identical(_entries[key], entry)) {
          _entries.remove(key);
          _entries[key] = _CacheEntry<V>.value(value, _now());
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

  void _touch(String key, _CacheEntry<V> entry) {
    _entries.remove(key);
    _entries[key] = entry;
  }

  bool _isExpired(_CacheEntry<V> entry) {
    final ttl = this.ttl;
    final insertedAt = entry.insertedAt;
    if (ttl == null || insertedAt == null) return false;
    return _now().difference(insertedAt) >= ttl;
  }

  void _evictIfNeeded() {
    if (_entries.length <= maxEntries) return;
    for (final key in _entries.keys) {
      if (!_entries[key]!.isPending) {
        _entries.remove(key);
        return;
      }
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
