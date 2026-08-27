import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../widgets/adaptive_deal_grid.dart';

class DealsScreen extends ConsumerWidget {
  const DealsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deals = ref.watch(dealsProvider);
    final watchers = ref.watch(watchersProvider).valueOrNull ?? const [];
    final catalog = ref.watch(catalogProvider).valueOrNull ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ranked deals'),
        actions: [
          IconButton(
            tooltip: 'Scan all watchers',
            onPressed: watchers.isEmpty
                ? null
                : () async {
                    final before = ref.read(alertsProvider).valueOrNull ?? const [];
                    await ref.read(watchersProvider.notifier).scanAll();
                    if (!context.mounted) return;
                    await announceBestDeals(ref, before);
                  },
            icon: const Icon(Icons.radar),
          ),
        ],
      ),
      body: deals.when(
        loading: () => const Center(child: CircularProgressIndicator(color: lookupLime)),
        error: (e, _) => Center(child: Text('Could not load deals: $e')),
        data: (items) {
          final feed = buildDealFeed(
            deals: items,
            watchers: watchers,
            catalog: catalog,
            ebayEnv: ref.watch(ebayStatusProvider).valueOrNull?.env,
          );
          final scannedAny = items.isNotEmpty;
          final missing = scannedAny ? feed.missingStores : feed.missingStores.take(5).toList();
          if (feed.matches.isEmpty && missing.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No deals yet. Create a watcher and scan to fill this board.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: lookupMuted, height: 1.4),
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
                if (missing.isNotEmpty) ...[
                  const Text(
                    'No listings from these stores',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  AdaptiveDealGrid(deals: missing),
                  if (feed.matches.isNotEmpty) const SizedBox(height: 16),
                ],
                if (feed.matches.isNotEmpty) ...[
                  const Text(
                    'Matches',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  AdaptiveDealGrid(
                    deals: feed.matches,
                    onTapDeal: (deal) => context.push('/deals/${deal.id}'),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}
