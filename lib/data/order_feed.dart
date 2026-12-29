import 'dart:async';

import '../models/order.dart';

/// One snapshot of an orders query, independent of Firestore.
class OrdersSnapshot {
  const OrdersSnapshot(this.orders, {required this.fromCache});

  /// Includes pending orders (total == 0), newest first.
  final List<SavedOrder> orders;

  /// Not (yet) confirmed by the server; may hold only part of the orders.
  final bool fromCache;
}

/// State of the staff orders list.
class OrdersFeed {
  const OrdersFeed(this.orders, {required this.complete});

  final List<SavedOrder> orders;

  /// All orders are known, so counts, "next appointment" and an empty search
  /// result are reliable.
  final bool complete;
}

/// Neither the server nor the local cache could deliver any order.
class OrdersOfflineException implements Exception {
  const OrdersOfflineException();

  @override
  String toString() => 'OrdersOfflineException: no connection, empty cache';
}

/// Emits the newest orders ([recent]) as soon as they are there, then loads
/// [all] orders and continues with those.
///
/// An empty snapshot from the cache says nothing about the server, so it is
/// reported as [OrdersOfflineException]; the feed keeps listening and
/// recovers once the server answers.
Stream<OrdersFeed> stagedOrdersFeed({
  required Stream<OrdersSnapshot> Function() recent,
  required Stream<OrdersSnapshot> Function() all,
}) {
  late final StreamController<OrdersFeed> out;
  StreamSubscription<OrdersSnapshot>? recentSub;
  StreamSubscription<OrdersSnapshot>? allSub;
  var allDelivered = false;

  void startAll() {
    allSub ??= all().listen((s) {
      if (s.fromCache && s.orders.isEmpty) {
        if (!allDelivered) out.addError(const OrdersOfflineException());
        return;
      }
      allDelivered = true;
      if (!s.fromCache) {
        recentSub?.cancel();
        recentSub = null;
      }
      out.add(OrdersFeed(s.orders, complete: !s.fromCache));
    }, onError: out.addError);
  }

  out = StreamController<OrdersFeed>(
    onListen: () {
      recentSub = recent().listen(
        (s) {
          if (!allDelivered && s.orders.isNotEmpty) {
            out.add(OrdersFeed(s.orders, complete: false));
          }
          startAll();
        },
        // The full query reports its own error; no need to fail twice.
        onError: (Object _) => startAll(),
      );
    },
    onCancel: () async {
      await recentSub?.cancel();
      await allSub?.cancel();
    },
  );
  return out.stream;
}
