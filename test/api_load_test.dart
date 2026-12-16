import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:oruma_app/services/app_cache.dart';
import 'package:oruma_app/services/home_visit_service.dart';

void main() {
  const ttl = Duration(minutes: 1);
  setUp(() {
    AppCache.clear();
    AppCache.currentUnitId = 'a';
  });

  test(
    'simultaneous reads share a loader only within a unit and key',
    () async {
      var calls = 0;
      Future<int> read(String key) =>
          AppCache.get(key, ttl: ttl, loader: () async => ++calls);
      final first = read('patients:alive');
      final second = read('patients:alive');
      final other = read('patients:dead');
      AppCache.currentUnitId = 'b';
      expect(
        await Future.wait([first, second, other, read('patients:alive')]),
        [1, 1, 2, 3],
      );
      expect(calls, 3);
    },
  );

  test('failed loaders are retryable', () async {
    await expectLater(
      AppCache.get<int>(
        'a',
        ttl: ttl,
        loader: () async => throw StateError('offline'),
      ),
      throwsStateError,
    );
    expect(await AppCache.get('a', ttl: ttl, loader: () async => 7), 7);
  });

  for (final action in ['clear', 'prefix', 'key']) {
    test('late response cannot replace fresh data after $action', () async {
      const key = 'patients:alive';
      final slow = Completer<int>();
      final first = AppCache.get(key, ttl: ttl, loader: () => slow.future);
      if (action == 'clear') AppCache.clear();
      if (action == 'prefix') AppCache.invalidatePrefix('patients:');
      if (action == 'key') AppCache.invalidate(key);
      expect(await AppCache.get(key, ttl: ttl, loader: () async => 2), 2);
      slow.complete(1);
      await first;
      expect(await AppCache.get(key, ttl: ttl, loader: () async => 3), 2);
    });
  }

  test('visit summary retains repeated dates and distinct timestamps', () {
    expect(
      HomeVisitService.countDates([
        '2026-01-01',
        '2026-01-01',
        '2026-01-01T22:00:00Z',
      ]),
      {'2026-01-01': 2, '2026-01-01T22:00:00Z': 1},
    );
  });
}
