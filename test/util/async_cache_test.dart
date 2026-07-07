import 'dart:async';

import 'package:bayhop/util/async_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KeyedAsyncCache', () {
    late DateTime current;
    setUp(() {
      current = DateTime(2026, 7, 6);
    });

    test('fetch on a fresh entry returns the cached value without '
        'invoking the fetcher again', () async {
      final cache = KeyedAsyncCache<String>(
        ttl: const Duration(minutes: 5),
        now: () => current,
      );
      var calls = 0;

      final first = await cache.fetch('a', () async {
        calls++;
        return 'one';
      });
      final second = await cache.fetch('a', () async {
        calls++;
        return 'two';
      });

      expect(first, 'one');
      expect(second, 'one');
      expect(calls, 1);
    });

    test(
      'concurrent fetches for the same key share one fetcher invocation',
      () async {
        final cache = KeyedAsyncCache<String>(now: () => current);
        final completer = Completer<String>();
        var calls = 0;
        Future<String> fetcher() {
          calls++;
          return completer.future;
        }

        final first = cache.fetch('a', fetcher);
        final second = cache.fetch('a', fetcher);
        // The in-flight entry is visible to other callers before the
        // fetcher completes, so a third call joins it too.
        final third = cache.fetch('a', fetcher);
        expect(calls, 1);

        completer.complete('result');
        final results = await Future.wait([first, second, third]);

        expect(results, ['result', 'result', 'result']);
        expect(calls, 1);
      },
    );

    test(
      'a thrown error propagates to every waiter and caches nothing',
      () async {
        final cache = KeyedAsyncCache<String>(now: () => current);
        final completer = Completer<String>();
        var calls = 0;
        Future<String> fetcher() {
          calls++;
          return completer.future;
        }

        final first = cache.fetch('a', fetcher);
        final second = cache.fetch('a', fetcher);
        completer.completeError(Exception('boom'));

        await expectLater(first, throwsException);
        await expectLater(second, throwsException);
        expect(calls, 1);

        final value = await cache.fetch('a', () async {
          calls++;
          return 'ok';
        });

        expect(value, 'ok');
        expect(calls, 2);
      },
    );

    test('an expired entry is refetched once the ttl elapses', () async {
      final cache = KeyedAsyncCache<String>(
        ttl: const Duration(minutes: 1),
        now: () => current,
      );
      var calls = 0;
      Future<String> fetcher() async {
        calls++;
        return 'v$calls';
      }

      final first = await cache.fetch('a', fetcher);
      current = current.add(const Duration(minutes: 2));
      final second = await cache.fetch('a', fetcher);

      expect(first, 'v1');
      expect(second, 'v2');
      expect(calls, 2);
    });

    test('a null ttl never expires', () async {
      final cache = KeyedAsyncCache<String>(now: () => current);
      var calls = 0;
      Future<String> fetcher() async {
        calls++;
        return 'v$calls';
      }

      final first = await cache.fetch('a', fetcher);
      current = current.add(const Duration(days: 365));
      final second = await cache.fetch('a', fetcher);

      expect(first, 'v1');
      expect(second, 'v1');
      expect(calls, 1);
    });

    test(
      'inserting beyond maxEntries evicts the least-recently-used entry, '
      'and a cache hit refreshes recency',
      () async {
        final cache = KeyedAsyncCache<String>(
          maxEntries: 2,
          now: () => current,
        );
        Future<String> fetcherFor(String value) => Future.value(value);

        await cache.fetch('a', () => fetcherFor('a-value'));
        await cache.fetch('b', () => fetcherFor('b-value'));
        // Touch 'a' so 'b' becomes the least-recently-used entry.
        await cache.fetch('a', () => fetcherFor('stale'));
        await cache.fetch('c', () => fetcherFor('c-value'));

        expect(cache.peek('a'), 'a-value');
        expect(cache.peek('b'), isNull);
        expect(cache.peek('c'), 'c-value');
      },
    );

    test('peek reads without fetching or affecting recency', () async {
      final cache = KeyedAsyncCache<String>(now: () => current);

      expect(cache.peek('a'), isNull);

      await cache.fetch('a', () async => 'a-value');
      expect(cache.peek('a'), 'a-value');
    });

    test('invalidate removes a single entry', () async {
      final cache = KeyedAsyncCache<String>(now: () => current);
      await cache.fetch('a', () async => 'a-value');
      await cache.fetch('b', () async => 'b-value');

      cache.invalidate('a');

      expect(cache.peek('a'), isNull);
      expect(cache.peek('b'), 'b-value');
    });

    test('clear removes every entry', () async {
      final cache = KeyedAsyncCache<String>(now: () => current);
      await cache.fetch('a', () async => 'a-value');
      await cache.fetch('b', () async => 'b-value');

      cache.clear();

      expect(cache.peek('a'), isNull);
      expect(cache.peek('b'), isNull);
    });

    test(
      'clear during an in-flight fetch leaves the cache empty once it '
      'completes',
      () async {
        final cache = KeyedAsyncCache<String>(now: () => current);
        final completer = Completer<String>();

        final pending = cache.fetch('a', () => completer.future);
        cache.clear();
        completer.complete('late-value');

        expect(await pending, 'late-value');
        expect(cache.peek('a'), isNull);
      },
    );

    test('a pending entry does not expire via ttl while in flight', () async {
      final cache = KeyedAsyncCache<String>(
        ttl: const Duration(minutes: 1),
        now: () => current,
      );
      final completer = Completer<String>();
      var calls = 0;
      Future<String> fetcher() {
        calls++;
        return completer.future;
      }

      final first = cache.fetch('a', fetcher);
      current = current.add(const Duration(hours: 1));
      final second = cache.fetch('a', fetcher);
      expect(calls, 1);

      completer.complete('value');
      expect(await first, 'value');
      expect(await second, 'value');
      expect(calls, 1);
    });

    test('a pending entry is not lru-evicted while in flight', () async {
      final cache = KeyedAsyncCache<String>(maxEntries: 1, now: () => current);
      final completer = Completer<String>();

      final pending = cache.fetch('a', () => completer.future);
      // Filling the single slot with another entry cannot evict 'a' while
      // its fetch is still in flight.
      await cache.fetch('b', () async => 'b-value');

      completer.complete('a-value');
      expect(await pending, 'a-value');
      expect(cache.peek('a'), 'a-value');
    });
  });
}
