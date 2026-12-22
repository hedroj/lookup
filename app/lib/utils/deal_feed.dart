import '../models/deal.dart';
import '../models/store.dart';
import '../models/watcher.dart';

int compareStores(Store a, Store b) {
  if (a.id == 'ebay') return -1;
  if (b.id == 'ebay') return 1;
  if (a.isGlobal != b.isGlobal) return a.isGlobal ? -1 : 1;
  return a.name.toLowerCase().compareTo(b.name.toLowerCase());
}

Set<String> effectiveStoreIds({
  required Watcher watcher,
  required List<Store> catalog,
}) {
  final catalogIds = {for (final store in catalog) store.id};
  final monitored = {
    for (final store in catalog)
      if (store.monitored) store.id,
  };
  var wanted = watcher.storeIds.isEmpty
      ? catalogIds
      : watcher.storeIds.toSet().intersection(catalogIds);
  if (wanted.isEmpty) wanted = catalogIds;
  if (monitored.isNotEmpty) {
    final masked = wanted.intersection(monitored);
    if (masked.isNotEmpty) return masked;
    return monitored;
  }
  return wanted;
}

/// Groups Google Shopping matches under each retailer, best deal first.
Map<String, List<Deal>> groupByRetailer(List<Deal> deals) {
  final groups = <String, List<Deal>>{};
  for (final deal in deals) {
    if (deal.isFromGoogleShopping) {
      groups.putIfAbsent(deal.storeName, () => []).add(deal);
    }
  }
  return groups;
}

class DealFeed {
  const DealFeed({required this.matches, required this.missingStores});

  final List<Deal> matches;
  final List<Deal> missingStores;

  List<Deal> get all => [...matches, ...missingStores];
}

DealFeed buildDealFeed({
  required List<Deal> deals,
  required List<Watcher> watchers,
  required List<Store> catalog,
  String? ebayEnv,
}) {
  final storesById = {for (final store in catalog) store.id: store};
  final allowedByWatcher = {
    for (final watcher in watchers)
      watcher.id: effectiveStoreIds(watcher: watcher, catalog: catalog),
  };

  final matches = deals.where((deal) {
    if (deal.isEmpty) return false;
    final allowed = allowedByWatcher[deal.watcherId];
    if (allowed == null) return true;
    return allowed.contains(deal.storeId);
  }).toList();

  final present = <String>{};
  for (final deal in deals) {
    if (!deal.isEmpty) present.add('${deal.watcherId}|${deal.storeId}');
  }
  for (final deal in matches) {
    present.add('${deal.watcherId}|${deal.storeId}');
  }

  final missing = <Deal>[];
  final seenMissing = <String>{};

  void addMissing(Deal deal) {
    final key = '${deal.watcherId}|${deal.storeId}';
    if (present.contains(key) || !seenMissing.add(key)) return;
    missing.add(deal);
  }

  for (final deal in deals.where((item) => item.isEmpty)) {
    final allowed = allowedByWatcher[deal.watcherId];
    if (allowed != null && !allowed.contains(deal.storeId)) continue;
    addMissing(deal);
  }

  for (final watcher in watchers.where((item) => item.active)) {
    final scanned = deals.any((deal) => deal.watcherId == watcher.id);
    final allowed = allowedByWatcher[watcher.id] ?? const <String>{};
    for (final storeId in _orderedStoreIds(allowed, storesById)) {
      final store = storesById[storeId];
      if (store == null) continue;
      addMissing(
        Deal.emptyForStore(
          watcher: watcher,
          store: store,
          scanned: scanned,
          ebayEnv: store.id == 'ebay' ? ebayEnv : null,
        ),
      );
    }
  }

  missing.sort((a, b) {
    if (a.storeId == 'ebay') return -1;
    if (b.storeId == 'ebay') return 1;
    return a.storeName.toLowerCase().compareTo(b.storeName.toLowerCase());
  });

  return DealFeed(matches: matches, missingStores: missing);
}

List<String> _orderedStoreIds(Set<String> ids, Map<String, Store> storesById) {
  final stores = [
    for (final id in ids)
      if (storesById[id] != null) storesById[id]!,
  ]..sort(compareStores);
  return [for (final store in stores) store.id];
}
