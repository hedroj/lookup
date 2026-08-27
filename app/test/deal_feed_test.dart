import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/store.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/utils/deal_feed.dart';

Store _store(String id, {bool monitored = false}) {
  return Store(
    id: id,
    name: id == 'ebay' ? 'eBay' : id,
    domain: '$id.com',
    category: 'Marketplace',
    departments: const ['Electronics'],
    url: 'https://$id.com',
    region: 'GLOBAL',
    countries: const ['*'],
    scope: 'global',
    monitored: monitored,
    initials: 'ST',
  );
}

Watcher _watcher({List<String> storeIds = const []}) {
  return Watcher(
    id: 'w1',
    query: 'AirPods',
    maxPrice: 150,
    minDiscountPercent: 15,
    storeIds: storeIds,
    active: true,
    createdAt: DateTime.utc(2026, 8, 26),
    dealCount: 0,
  );
}

Deal _deal({required String storeId, bool empty = false}) {
  return Deal(
    id: 'd-$storeId',
    watcherId: 'w1',
    watcherQuery: 'AirPods',
    storeId: storeId,
    storeName: storeId,
    storeDomain: '$storeId.com',
    title: empty ? 'No listings' : 'AirPods',
    url: 'https://example.com',
    imageUrl: '',
    currentPrice: empty ? 0 : 99,
    originalPrice: empty ? 0 : 149,
    discountPercent: empty ? 0 : 30,
    score: empty ? -100 : 80,
    isBest: false,
    isEmpty: empty,
    foundAt: DateTime.utc(2026, 8, 26),
  );
}

void main() {
  test('deselecting a monitored store hides its deals', () {
    final catalog = [
      _store('amazon', monitored: true),
      _store('ebay', monitored: true),
    ];
    final feed = buildDealFeed(
      deals: [_deal(storeId: 'amazon'), _deal(storeId: 'ebay')],
      watchers: [_watcher()],
      catalog: catalog,
    );
    expect(feed.matches.map((d) => d.storeId), ['amazon', 'ebay']);

    final after = buildDealFeed(
      deals: [_deal(storeId: 'amazon'), _deal(storeId: 'ebay')],
      watchers: [_watcher()],
      catalog: [
        _store('amazon', monitored: false),
        _store('ebay', monitored: true),
      ],
    );
    expect(after.matches.map((d) => d.storeId), ['ebay']);
  });

  test('eBay appears in missing stores when it has no match', () {
    final feed = buildDealFeed(
      deals: [_deal(storeId: 'amazon')],
      watchers: [_watcher()],
      catalog: [
        _store('amazon', monitored: true),
        _store('ebay', monitored: true),
      ],
    );
    expect(feed.matches.map((d) => d.storeId), ['amazon']);
    expect(feed.missingStores.first.storeId, 'ebay');
    expect(feed.missingStores.first.isEmpty, isTrue);
    expect(feed.missingStores.first.ebayEnv, isNull);

    final withEnv = buildDealFeed(
      deals: [_deal(storeId: 'amazon')],
      watchers: [_watcher()],
      catalog: [
        _store('amazon', monitored: true),
        _store('ebay', monitored: true),
      ],
      ebayEnv: 'sandbox',
    );
    expect(withEnv.missingStores.first.ebayEnv, 'sandbox');
  });
}
