import '../models/deal.dart';
import '../models/watcher.dart';

/// Active watchers that have never been scanned (no deal rows in the DB yet).
List<Watcher> watchersPendingInitialScan({
  required List<Watcher> watchers,
  required List<Deal> deals,
}) {
  return [
    for (final watcher in watchers)
      if (watcher.active && !deals.any((deal) => deal.watcherId == watcher.id)) watcher,
  ];
}
