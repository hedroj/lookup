import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../utils/user_errors.dart';
import '../widgets/adaptive_deal_grid.dart';
import '../widgets/async_error_view.dart';

class WatcherDealsScreen extends ConsumerStatefulWidget {
  const WatcherDealsScreen({
    super.key,
    required this.watcherId,
    this.storeId,
  });

  final String watcherId;
  final String? storeId;

  @override
  ConsumerState<WatcherDealsScreen> createState() => _WatcherDealsScreenState();
}

class _WatcherDealsScreenState extends ConsumerState<WatcherDealsScreen> {
  bool _scanning = false;

  Future<void> _scan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final before = ref.read(alertsProvider).valueOrNull ?? const [];
      await ref.read(watchersProvider.notifier).scan(widget.watcherId);
      if (!mounted) return;
      await ref.read(dealsProvider.notifier).refresh();
      await announceBestDeals(ref, before);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            userErrorMessage(e, fallback: "Scan couldn't finish. Try again in a moment."),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final watchers = ref.watch(watchersProvider).valueOrNull ?? const [];
    Watcher? watcher;
    for (final item in watchers) {
      if (item.id == widget.watcherId) {
        watcher = item;
        break;
      }
    }
    final deals = ref.watch(dealsProvider);
    final catalog = ref.watch(catalogProvider).valueOrNull ?? const [];
    final ebayEnv = ref.watch(ebayStatusProvider).valueOrNull?.env;
    final storeFilter = widget.storeId;

    if (watcher == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Watcher deals')),
        body: const Center(child: Text('Watcher not found.')),
      );
    }

    final activeWatcher = watcher;
    final storeName = storeFilter == null
        ? null
        : catalog
            .where((store) => store.id == storeFilter)
            .map((store) => store.name)
            .firstOrNull;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          storeFilter == null
              ? activeWatcher.query
              : '${storeName ?? storeFilter} · ${activeWatcher.query}',
        ),
        actions: [
          if (_scanning)
            const Padding(
              padding: EdgeInsets.only(right: 16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'Scan this watcher',
              onPressed: _scan,
              icon: const Icon(Icons.radar),
            ),
        ],
      ),
      body: deals.when(
        loading: () => const Center(child: CircularProgressIndicator(color: lookupLime)),
        error: (e, st) {
          logAppError('watcher-deals', e, st);
          return AsyncErrorView(
            error: e,
            title: "Couldn't load deals.",
            onRetry: () => ref.read(dealsProvider.notifier).refresh(),
          );
        },
        data: (items) {
          final feed = buildDealFeed(
            deals: items.where((deal) => deal.watcherId == activeWatcher.id).toList(),
            watchers: [activeWatcher],
            catalog: catalog,
            ebayEnv: ebayEnv,
          );
          final visibleFeed = storeFilter == null
              ? feed
              : DealFeed(
                  matches: feed.matches.where((deal) => deal.storeId == storeFilter).toList(),
                  missingStores:
                      feed.missingStores.where((deal) => deal.storeId == storeFilter).toList(),
                );

          if (visibleFeed.matches.isEmpty && visibleFeed.missingStores.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  storeFilter == null
                      ? 'No results yet for "${activeWatcher.query}". Tap scan to search stores.'
                      : 'No results yet from ${storeName ?? storeFilter} for "${activeWatcher.query}".',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: lookupMuted, height: 1.4),
                ),
              ),
            );
          }

          return RefreshIndicator(
            color: lookupLime,
            onRefresh: () => ref.read(dealsProvider.notifier).refresh(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(
                  [
                    activeWatcher.isFullSentence ? 'Full sentence' : 'Any keyword',
                    if (activeWatcher.maxPrice != null)
                      'Max \$${activeWatcher.maxPrice!.toStringAsFixed(0)}',
                    'Min ${activeWatcher.minDiscountPercent.round()}% off',
                  ].join(' · '),
                  style: const TextStyle(color: lookupMuted, fontSize: 12, height: 1.35),
                ),
                if (visibleFeed.matches.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Matches',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  AdaptiveDealGrid(
                    deals: visibleFeed.matches,
                    onTapDeal: (deal) => context.push('/deals/${deal.id}'),
                  ),
                ],
                if (visibleFeed.missingStores.isNotEmpty) ...[
                  SizedBox(height: visibleFeed.matches.isEmpty ? 16 : 20),
                  const Text(
                    'No listings from this store',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  AdaptiveDealGrid(deals: visibleFeed.missingStores),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
