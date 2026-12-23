import '../models/deal.dart';
import '../models/watcher.dart';

/// The server rescans active watchers this often. Older results mean it was off.
const rescanEvery = Duration(hours: 2);

/// Active watchers to scan when the app opens: never scanned, or not recently.
List<Watcher> watchersDueForScan(List<Watcher> watchers, DateTime now) {
  return [
    for (final watcher in watchers)
      if (watcher.active &&
          (watcher.lastScannedAt == null ||
              now.difference(watcher.lastScannedAt!) >= rescanEvery))
        watcher,
  ];
}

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
