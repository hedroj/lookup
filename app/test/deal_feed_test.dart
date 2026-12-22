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

Watcher _watcher({String id = 'w1', String query = 'AirPods', List<String> storeIds = const []}) {
  return Watcher(
    id: id,
    query: query,
    maxPrice: 150,
    minDiscountPercent: 15,
    storeIds: storeIds,
    active: true,
    createdAt: DateTime.utc(2026, 8, 26),
    dealCount: 0,
  );
}

Deal _deal({
  String watcherId = 'w1',
  String watcherQuery = 'AirPods',
  required String storeId,
  bool empty = false,
  String? storeName,
}) {
  return Deal(
    id: 'd-$watcherId-$storeId',
    watcherId: watcherId,
    watcherQuery: watcherQuery,
    storeId: storeId,
    storeName: storeName ?? storeId,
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

  test('Google Shopping matches are grouped under each retailer', () {
    final groups = groupByRetailer([
      _deal(storeId: googleShoppingStoreId, storeName: 'Walmart'),
      _deal(storeId: 'ebay'),
      _deal(storeId: googleShoppingStoreId, storeName: 'Best Buy'),
      _deal(storeId: googleShoppingStoreId, storeName: 'Walmart'),
    ]);
    expect(groups.keys, ['Walmart', 'Best Buy']);
    expect(groups['Walmart'], hasLength(2));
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

  test('feeds scoped to one watcher do not inherit another watcher eBay empty row', () {
    final catalog = [
      _store('ebay', monitored: true),
    ];
    final monitorHolder = _watcher(id: 'w1', query: 'Monitor holder');
    final electricRange = _watcher(id: 'w2', query: 'electric range');
    final allDeals = [
      _deal(watcherId: 'w1', watcherQuery: 'Monitor holder', storeId: 'ebay'),
      _deal(
        watcherId: 'w2',
        watcherQuery: 'electric range',
        storeId: 'ebay',
        empty: true,
      ),
    ];

    final monitorFeed = buildDealFeed(
      deals: allDeals.where((deal) => deal.watcherId == monitorHolder.id).toList(),
      watchers: [monitorHolder],
      catalog: catalog,
    );
    final rangeFeed = buildDealFeed(
      deals: allDeals.where((deal) => deal.watcherId == electricRange.id).toList(),
      watchers: [electricRange],
      catalog: catalog,
    );

    expect(monitorFeed.matches, hasLength(1));
    expect(monitorFeed.missingStores.where((deal) => deal.storeId == 'ebay'), isEmpty);
    expect(rangeFeed.matches, isEmpty);
    expect(rangeFeed.missingStores.single.storeId, 'ebay');
  });
}
