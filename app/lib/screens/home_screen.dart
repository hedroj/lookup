import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/deal.dart';
import '../models/store.dart';
import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../utils/startup_scan.dart';
import '../utils/user_errors.dart';
import '../widgets/adaptive_deal_grid.dart';
import '../widgets/async_error_view.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stores = ref.watch(catalogProvider);
    final watchers = ref.watch(watchersProvider);
    final deals = ref.watch(dealsProvider);
    final catalog = stores.valueOrNull ?? const [];
    final watcherItems = watchers.valueOrNull ?? const [];
    final dealItems = deals.valueOrNull ?? const [];
    final ebayEnv = ref.watch(ebayStatusProvider).valueOrNull?.env;
    final scanningIds = ref.watch(scanningWatcherIdsProvider);
    final activeWatchers = watcherItems.where((w) => w.active).toList();
    final watcherFeeds = [
      for (final watcher in activeWatchers)
        MapEntry(
          watcher,
          buildDealFeed(
            deals: dealItems.where((deal) => deal.watcherId == watcher.id).toList(),
            watchers: [watcher],
            catalog: catalog,
            ebayEnv: ebayEnv,
          ),
        ),
    ];
    final totalMatches = watcherFeeds.fold<int>(
      0,
      (sum, entry) => sum + entry.value.matches.length,
    );
    final monitored = catalog.where((s) => s.monitored).length;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: lookupLime,
          onRefresh: () async {
            await ref.read(catalogProvider.notifier).refresh();
            await ref.read(watchersProvider.notifier).refresh();
            await ref.read(alertsProvider.notifier).refresh();
            ref.invalidate(ebayStatusProvider);
            final watchers = ref.read(watchersProvider).valueOrNull ?? const [];
            final deals = ref.read(dealsProvider).valueOrNull ?? const [];
            for (final watcher in watchersPendingInitialScan(watchers: watchers, deals: deals)) {
              try {
                await ref.read(watchersProvider.notifier).scan(watcher.id);
              } catch (e, st) {
                logAppError('refresh-scan:${watcher.id}', e, st);
              }
            }
            await ref.read(dealsProvider.notifier).refresh();
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
            children: [
              const Text(
                'LOOKUP',
                style: TextStyle(
                  color: lookupLime,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Watch the sales.\nCatch the drop.',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 18),
              _StatsRow(
                stores: monitored,
                watchers: watchers.valueOrNull?.length ?? 0,
                deals: totalMatches,
              ),
              const SizedBox(height: 22),
              if ((watchers.valueOrNull ?? const []).isEmpty && watchers.hasValue)
                _EmptyCta(
                  title: 'Create your first watcher',
                  body:
                      'Set a product, a max price, and a minimum discount. If you skip stores, Lookup searches every major shop for your country plus worldwide stores.',
                  action: 'New watcher',
                  onTap: () => context.push('/watchers/new'),
                )
              else if (monitored == 0 && stores.hasValue)
                _EmptyCta(
                  title: 'Optional: pick stores',
                  body:
                      'Watchers already search all stores. Choose a shorter list here if you want to limit where Lookup looks.',
                  action: 'Discover stores',
                  onTap: () => context.go('/stores'),
                ),
              const SizedBox(height: 8),
              _Section(
                title: 'Watchers',
                trailing: TextButton(
                  onPressed: () => context.push('/watchers/new'),
                  child: const Text('Add'),
                ),
                child: watchers.when(
                  loading: () => const _BoxLoader(),
                  error: (e, st) {
                    logAppError('watchers', e, st);
                    return AsyncErrorView(
                      error: e,
                      title: "Couldn't load watchers.",
                      compact: true,
                      onRetry: () => ref.read(watchersProvider.notifier).refresh(),
                    );
                  },
                  data: (items) {
                    if (items.isEmpty) {
                      return const Text(
                        'No watchers yet.',
                        style: TextStyle(color: lookupMuted),
                      );
                    }
                    DealFeed? feedFor(Watcher watcher) {
                      for (final entry in watcherFeeds) {
                        if (entry.key.id == watcher.id) return entry.value;
                      }
                      return null;
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final watcher in items) ...[
                          _HomeWatcherCard(watcher: watcher, catalog: catalog),
                          _HomeWatcherInlineDeals(
                            watcher: watcher,
                            catalog: catalog,
                            feed: feedFor(watcher),
                            isScanning: scanningIds.contains(watcher.id),
                            onTapDeal: (deal) => context.push('/deals/${deal.id}'),
                          ),
                          const SizedBox(height: 12),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: lookupLime,
        foregroundColor: lookupOnLime,
        onPressed: () => context.push('/watchers/new'),
        icon: const Icon(Icons.add),
        label: const Text('Watcher'),
      ),
    );
  }
}

class _HomeWatcherInlineDeals extends StatelessWidget {
  const _HomeWatcherInlineDeals({
    required this.watcher,
    required this.catalog,
    required this.feed,
    required this.isScanning,
    required this.onTapDeal,
  });

  final Watcher watcher;
  final List<Store> catalog;
  final DealFeed? feed;
  final bool isScanning;
  final void Function(Deal deal) onTapDeal;

  static const _previewCount = 2;

  @override
  Widget build(BuildContext context) {
    final feed = this.feed;
    final hasContent = feed != null && (feed.matches.isNotEmpty || feed.missingStores.isNotEmpty);

    if (!hasContent && isScanning) {
      return const Padding(
        padding: EdgeInsets.only(top: 10, left: 4, right: 4),
        child: _WatcherScanningRow(),
      );
    }

    if (!hasContent) {
      return const SizedBox.shrink();
    }

    final storesById = {for (final store in catalog) store.id: store};
    final allowed = effectiveStoreIds(watcher: watcher, catalog: catalog);
    final matchesByStore = <String, List<Deal>>{};
    for (final deal in feed.matches) {
      matchesByStore.putIfAbsent(deal.storeId, () => []).add(deal);
    }
    final missingByStore = {
      for (final deal in feed.missingStores) deal.storeId: deal,
    };
    final storeIds = _orderedStoreIds(allowed, storesById);

    return Padding(
      padding: const EdgeInsets.only(top: 4, left: 4, right: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isScanning) ...[
            const _WatcherScanningRow(),
            const SizedBox(height: 8),
          ],
          for (final section in [
            for (final storeId in storeIds)
              _storeSection(
                context,
                storeId: storeId,
                store: storesById[storeId],
                matches: matchesByStore[storeId] ?? const [],
                emptyDeal: missingByStore[storeId],
              ),
          ])
            if (section != null) section,
        ],
      ),
    );
  }

  Widget? _storeSection(
    BuildContext context, {
    required String storeId,
    required Store? store,
    required List<Deal> matches,
    required Deal? emptyDeal,
  }) {
    if (matches.isEmpty && emptyDeal == null) return null;

    final storeName = store?.name ?? matches.firstOrNull?.storeName ?? storeId;
    final preview = matches.take(_previewCount).toList();
    final hasMore = matches.length > _previewCount;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            storeName,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: lookupMuted,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 8),
          if (preview.isNotEmpty)
            AdaptiveDealGrid(
              deals: preview,
              onTapDeal: onTapDeal,
            ),
          if (matches.isEmpty && emptyDeal != null)
            AdaptiveDealGrid(deals: [emptyDeal]),
          if (hasMore) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => context.push(
                  '/watchers/${watcher.id}/deals?store=$storeId',
                ),
                child: Text('See all ${matches.length} matches'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

List<String> _orderedStoreIds(Set<String> ids, Map<String, Store> storesById) {
  final stores = [
    for (final id in ids)
      if (storesById[id] != null) storesById[id]!,
  ]..sort(compareStores);
  return [for (final store in stores) store.id];
}

class _HomeWatcherCard extends ConsumerStatefulWidget {
  const _HomeWatcherCard({
    required this.watcher,
    required this.catalog,
  });

  final Watcher watcher;
  final List<Store> catalog;

  @override
  ConsumerState<_HomeWatcherCard> createState() => _HomeWatcherCardState();
}

class _HomeWatcherCardState extends ConsumerState<_HomeWatcherCard> {
  double? _draftOff;
  bool _busy = false;
  bool _toggling = false;

  double get _off {
    final raw = _draftOff ?? widget.watcher.minDiscountPercent;
    return raw.clamp(0, 70);
  }

  Future<void> _runScan() async {
    if (ref.read(scanningWatcherIdsProvider).contains(widget.watcher.id)) return;
    try {
      final before = ref.read(alertsProvider).valueOrNull ?? const [];
      await ref.read(watchersProvider.notifier).scan(widget.watcher.id);
      if (!mounted) return;
      await announceBestDeals(ref, before);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Scan finished for "${widget.watcher.query}"')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(e, fallback: "Scan couldn't finish. Try again in a moment."),
          ),
        ),
      );
    }
  }

  Future<void> _setActive(bool active) async {
    if (_toggling) return;
    setState(() => _toggling = true);
    try {
      await ref.read(watchersProvider.notifier).setActive(widget.watcher.id, active);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(e, fallback: "Couldn't update the watcher. Try again in a moment."),
          ),
        ),
      );
      return;
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
    if (active && mounted) await _runScan();
  }

  Future<void> _commit(double value) async {
    if (_busy || ref.read(scanningWatcherIdsProvider).contains(widget.watcher.id)) return;
    if (value.round() == widget.watcher.minDiscountPercent.round()) {
      setState(() => _draftOff = null);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(watchersProvider.notifier).setMinDiscount(widget.watcher.id, value);
      if (!mounted || !widget.watcher.active) return;
      await _runScan();
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _draftOff = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final watcher = widget.watcher;
    final isScanning = ref.watch(scanningWatcherIdsProvider).contains(watcher.id);
    final stores = effectiveStoreIds(watcher: watcher, catalog: widget.catalog).length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => context.push('/watchers/${watcher.id}/edit'),
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6, bottom: 4, right: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            watcher.query,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                              color: watcher.active ? null : lookupMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              watcher.isFullSentence ? 'Full sentence' : 'Any keyword',
                              if (watcher.maxPrice != null)
                                'Max \$${watcher.maxPrice!.toStringAsFixed(0)}',
                              '$stores stores',
                            ].join(' · '),
                            style: const TextStyle(color: lookupMuted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Edit stores and criteria',
                  onPressed: () => context.push('/watchers/${watcher.id}/edit'),
                  icon: const Icon(Icons.edit_outlined, color: lookupCream),
                ),
                IconButton(
                  tooltip: watcher.active ? 'Scan now' : 'Activate to scan',
                  onPressed: _busy || isScanning || !watcher.active ? null : _runScan,
                  icon: isScanning
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
                        )
                      : Icon(
                          Icons.radar,
                          color: _busy || !watcher.active ? lookupMuted : lookupLime,
                        ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(
                children: [
                  Text(
                    'Min ${_off.round()}% off',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                  if (_busy || isScanning) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
                    ),
                  ],
                  const Spacer(),
                  Text(
                    watcher.active ? 'Active' : 'Inactive',
                    style: const TextStyle(color: lookupMuted, fontSize: 12),
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: watcher.active ? 'Deactivate watcher' : 'Activate watcher',
                    child: Switch(
                      value: watcher.active,
                      activeTrackColor: lookupLime,
                      activeThumbColor: lookupOnLime,
                      onChanged: _toggling ? null : _setActive,
                    ),
                  ),
                ],
              ),
            ),
            Slider(
              value: _off,
              min: 0,
              max: 70,
              divisions: 14,
              label: '${_off.round()}%',
              activeColor: lookupLime,
              onChanged: _busy || isScanning ? null : (v) => setState(() => _draftOff = v),
              onChangeEnd: _busy || isScanning ? null : _commit,
            ),
          ],
        ),
      ),
    );
  }
}

class _WatcherScanningRow extends StatelessWidget {
  const _WatcherScanningRow();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
        ),
        SizedBox(width: 8),
        Text(
          'Searching stores…',
          style: TextStyle(color: lookupMuted, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.stores,
    required this.watchers,
    required this.deals,
  });

  final int stores;
  final int watchers;
  final int deals;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _Stat(
          label: 'Stores',
          value: '$stores',
          background: const Color(0xFFE8D5A3),
          valueColor: lookupDeep,
          labelColor: lookupMuted,
        ),
        const SizedBox(width: 8),
        _Stat(
          label: 'Watchers',
          value: '$watchers',
          background: lookupCard,
          valueColor: lookupLime,
          labelColor: lookupMuted,
        ),
        const SizedBox(width: 8),
        _Stat(
          label: 'Deals',
          value: '$deals',
          background: const Color(0xFFDBEAFE),
          valueColor: lookupDeep,
          labelColor: lookupMuted,
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.background,
    required this.valueColor,
    required this.labelColor,
  });

  final String label;
  final String value;
  final Color background;
  final Color valueColor;
  final Color labelColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: lookupLine),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: valueColor,
              ),
            ),
            Text(label, style: TextStyle(color: labelColor, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const Spacer(),
            if (trailing != null) trailing!,
          ],
        ),
        const SizedBox(height: 8),
        child,
      ],
    );
  }
}

class _EmptyCta extends StatelessWidget {
  const _EmptyCta({
    required this.title,
    required this.body,
    required this.action,
    required this.onTap,
  });

  final String title;
  final String body;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFE8D5A3),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: lookupLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: lookupDeep,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: const TextStyle(color: lookupMuted, height: 1.4),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

class _BoxLoader extends StatelessWidget {
  const _BoxLoader();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Center(child: CircularProgressIndicator(color: lookupLime)),
    );
  }
}
