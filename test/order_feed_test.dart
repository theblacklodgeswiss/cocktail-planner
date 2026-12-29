import 'dart:async';

import 'package:cocktail_planer/data/local_cache.dart';
import 'package:cocktail_planer/data/order_feed.dart';
import 'package:cocktail_planer/models/order.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

SavedOrder order(
  String id, {
  DateTime? date,
  double total = 100,
  OrderStatus status = OrderStatus.quote,
}) => SavedOrder(
  id: id,
  name: id,
  date: date ?? DateTime(2026, 6, 1),
  items: const [],
  total: total,
  personCount: 50,
  drinkerType: 'normal',
  currency: 'CHF',
  status: status,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('stagedOrdersFeed', () {
    late StreamController<OrdersSnapshot> recent;
    late StreamController<OrdersSnapshot> all;
    late List<String> log;
    late StreamSubscription<OrdersFeed> sub;
    var allStarted = false;

    setUp(() {
      recent = StreamController();
      all = StreamController();
      log = [];
      allStarted = false;
      sub = stagedOrdersFeed(
        recent: () => recent.stream,
        all: () {
          allStarted = true;
          return all.stream;
        },
      ).listen(
        (f) => log.add('${f.orders.length} ${f.complete}'),
        onError: (Object e) => log.add('$e'),
      );
    });

    test('newest first, then everything', () async {
      expect(allStarted, isFalse);
      recent.add(OrdersSnapshot([order('a')], fromCache: false));
      await pumpEventQueue();
      expect(log, ['1 false']);
      expect(allStarted, isTrue);
      all.add(OrdersSnapshot([order('a'), order('b')], fromCache: false));
      await pumpEventQueue();
      expect(log, ['1 false', '2 true']);
      expect(recent.hasListener, isFalse);
      await sub.cancel();
      expect(all.hasListener, isFalse);
    });

    test('a cached list is incomplete until the server confirms it', () async {
      recent.add(OrdersSnapshot([order('a')], fromCache: true));
      await pumpEventQueue();
      all.add(OrdersSnapshot([order('a'), order('b')], fromCache: true));
      all.add(OrdersSnapshot([order('a'), order('b')], fromCache: false));
      await pumpEventQueue();
      expect(log, ['1 false', '2 false', '2 true']);
    });

    test('offline with an empty cache is an error and recovers', () async {
      recent.add(const OrdersSnapshot([], fromCache: true));
      await pumpEventQueue();
      all.add(const OrdersSnapshot([], fromCache: true));
      await pumpEventQueue();
      expect(log.single, contains('OrdersOfflineException'));
      all.add(OrdersSnapshot([order('a')], fromCache: false));
      await pumpEventQueue();
      expect(log.last, '1 true');
    });

    test('no orders on the server is a valid, empty list', () async {
      recent.add(const OrdersSnapshot([], fromCache: false));
      await pumpEventQueue();
      all.add(const OrdersSnapshot([], fromCache: false));
      await pumpEventQueue();
      expect(log, ['0 true']);
    });

    test('an error reaches the screen once', () async {
      recent.addError('denied');
      await pumpEventQueue();
      expect(log, isEmpty);
      all.addError('denied');
      await pumpEventQueue();
      expect(log, ['denied']);
    });
  });

  test('isExpiredQuote: open offers after the event day only', () {
    final now = DateTime(2026, 12, 29, 12);
    final yesterday = DateTime(2026, 12, 28, 23);
    expect(isExpiredQuote(order('a', date: yesterday), now), isTrue);
    expect(isExpiredQuote(order('a', date: DateTime(2026, 12, 29)), now), isFalse);
    expect(isExpiredQuote(order('a', date: DateTime(2027, 1, 16)), now), isFalse);
    expect(isExpiredQuote(order('a', date: yesterday, total: 0), now), isFalse);
    for (final s in OrderStatus.values.where((s) => s != OrderStatus.quote)) {
      expect(isExpiredQuote(order('a', date: yesterday, status: s), now), isFalse);
    }
  });

  test('cache is cleared once after a sign-out, a failure is retried', () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    Future<void> ok() async => calls++;
    await clearLocalCacheIfRequested(clear: ok);
    expect(calls, 0);
    await requestLocalCacheClear();
    await clearLocalCacheIfRequested(clear: () async => throw 'in use');
    await clearLocalCacheIfRequested(clear: ok);
    await clearLocalCacheIfRequested(clear: ok);
    expect(calls, 1);
  });
}
