import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/utils/startup_scan.dart';

Watcher _watcher(String id, {bool active = true}) => Watcher(
      id: id,
      query: id,
      matchMode: 'anyKeyword',
      maxPrice: null,
      minDiscountPercent: 15,
      storeIds: const [],
      active: active,
      createdAt: DateTime.utc(2026, 8, 24),
      dealCount: 0,
    );

Deal _deal(String watcherId) => Deal(
      id: 'd-$watcherId',
      watcherId: watcherId,
      watcherQuery: watcherId,
      storeId: 'ebay',
      storeName: 'eBay',
      storeDomain: 'ebay.com',
      title: 'Item',
      url: 'https://ebay.com',
      imageUrl: '',
      currentPrice: 10,
      originalPrice: 20,
      discountPercent: 50,
      score: 80,
      isBest: false,
      foundAt: DateTime.utc(2026, 8, 24),
    );

void main() {
  test('watchersPendingInitialScan returns only active unscanned watchers', () {
    final pending = watchersPendingInitialScan(
      watchers: [_watcher('w1'), _watcher('w2'), _watcher('w3', active: false)],
      deals: [_deal('w1')],
    );

    expect(pending.map((w) => w.id).toList(), ['w2']);
  });
}
