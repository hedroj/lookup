import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/utils/startup_scan.dart';

Watcher _watcher(String id, {bool active = true, DateTime? lastScannedAt}) => Watcher(
      id: id,
      query: id,
      matchMode: 'anyKeyword',
      maxPrice: null,
      minDiscountPercent: 15,
      storeIds: const [],
      active: active,
      createdAt: DateTime.utc(2026, 8, 24),
      dealCount: 0,
      lastScannedAt: lastScannedAt,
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

  test('watchersDueForScan returns active watchers not scanned for two hours', () {
    final now = DateTime.utc(2026, 8, 24, 12);
    final due = watchersDueForScan([
      _watcher('never'),
      _watcher('old', lastScannedAt: now.subtract(const Duration(hours: 2))),
      _watcher('recent', lastScannedAt: now.subtract(const Duration(minutes: 119))),
      _watcher('off', active: false),
    ], now);

    expect(due.map((w) => w.id).toList(), ['never', 'old']);
  });

  test('the last scan time from the API is read as UTC', () {
    final watcher = Watcher.fromJson({
      'id': 'w1',
      'query': 'lamp',
      'createdAt': '2026-08-24T12:00:00',
      'lastScannedAt': '2026-08-24T12:00:00Z',
    });

    expect(watcher.lastScannedAt, DateTime.utc(2026, 8, 24, 12));
  });
}
