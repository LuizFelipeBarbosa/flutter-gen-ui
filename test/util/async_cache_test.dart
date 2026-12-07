import 'dart:async';

import 'package:bayhop/util/async_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  setUp(() => now = DateTime(2026, 7, 6));

  KeyedAsyncCache<String> mk({Duration? ttl, int max = 128}) =>
      KeyedAsyncCache<String>(ttl: ttl, maxEntries: max, now: () => now);
  Completer<String> cp() => Completer<String>();

  test(
    'TTL caching, expiry, null TTL, concurrent dedup, error retry',
    () async {
      var n = 0;
      Future<String> next() async => 'v${++n}';
      final timed = mk(ttl: const Duration(minutes: 1));
      expect(await timed.fetch('a', next), 'v1');
      expect((await timed.fetch('a', next), n), ('v1', 1));
      now = now.add(const Duration(minutes: 2));
      expect((await timed.fetch('a', next), n), ('v2', 2));

      n = 0;
      final c = mk();
      expect(await c.fetch('a', next), 'v1');
      now = now.add(const Duration(days: 365));
      expect((await c.fetch('a', next), n), ('v1', 1));

      var calls = 0;
      Future<String> run(Completer<String> x) {
        calls++;
        return x.future;
      }

      final ok = cp();
      final all = [for (var i = 0; i < 3; i++) c.fetch('x', () => run(ok))];
      expect(calls, 1);
      ok.complete('result');
      expect(await Future.wait(all), ['result', 'result', 'result']);
      expect(calls, 1);

      final err = cp();
      calls = 0;
      final f1 = c.fetch('b', () => run(err));
      final f2 = c.fetch('b', () => run(err));
      err.completeError(Exception('boom'));
      await expectLater(f1, throwsException);
      await expectLater(f2, throwsException);
      expect(calls, 1);
      expect(await c.fetch('b', () async => 'ok${++calls}'), 'ok2');
    },
  );

  test('LRU, peek, invalidate, clear, and in-flight safety', () async {
    final lru = mk(max: 2);
    for (final (k, v) in const [
      ('a', 'a'),
      ('b', 'b'),
      ('a', 'x'),
      ('c', 'c'),
    ]) {
      await lru.fetch(k, () async => v);
    }
    expect((lru.peek('a'), lru.peek('b'), lru.peek('c')), ('a', null, 'c'));

    final c = mk();
    expect(c.peek('a'), isNull);
    await c.fetch('a', () async => 'a');
    await c.fetch('b', () async => 'b');
    expect(c.peek('a'), 'a');
    c.invalidate('a');
    expect((c.peek('a'), c.peek('b')), (null, 'b'));
    c.clear();
    expect((c.peek('a'), c.peek('b')), (null, null));

    final cp0 = cp();
    final p0 = c.fetch('a', () => cp0.future);
    c.clear();
    cp0.complete('late');
    expect((await p0, c.peek('a')), ('late', null));

    final timed = mk(ttl: const Duration(minutes: 1));
    final cp1 = cp();
    var calls = 0;
    Future<String> load() {
      calls++;
      return cp1.future;
    }

    final p1 = timed.fetch('a', load);
    now = now.add(const Duration(hours: 1));
    final p2 = timed.fetch('a', load);
    expect(calls, 1);
    cp1.complete('v');
    expect((await p1, await p2, calls), ('v', 'v', 1));

    final one = mk(max: 1);
    final cp2 = cp();
    final p3 = one.fetch('a', () => cp2.future);
    await one.fetch('b', () async => 'b');
    cp2.complete('a');
    expect((await p3, one.peek('a')), ('a', 'a'));
  });
}
