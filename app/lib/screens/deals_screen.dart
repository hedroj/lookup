import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/deal.dart';
import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../widgets/watcher_deals_panel.dart';
import '../widgets/async_error_view.dart';

class DealsScreen extends ConsumerWidget {
  const DealsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deals = ref.watch(dealsProvider);
    final dealItems = deals.valueOrNull;
    final watchers = ref.watch(watchersProvider).valueOrNull ?? const [];
    final catalog = ref.watch(catalogProvider).valueOrNull ?? const [];
    final scanningIds = ref.watch(scanningWatcherIdsProvider);

    if (dealItems == null && deals.isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ranked deals')),
        body: const Center(child: CircularProgressIndicator(color: lookupLime)),
      );
    }

    if (deals.hasError && dealItems == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Ranked deals')),
        body: AsyncErrorView(
          error: deals.error!,
          title: "Couldn't load deals.",
          onRetry: () => ref.read(dealsProvider.notifier).refresh(),
        ),
      );
    }

    final items = dealItems ?? const <Deal>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ranked deals'),
        actions: [
          if (scanningIds.isNotEmpty)
            const Padding(
              padding: EdgeInsets.only(right: 8),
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
              tooltip: 'Scan all watchers',
              onPressed: watchers.every((w) => !w.active)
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
      body: Builder(
        builder: (context) {
          final ebayEnv = ref.watch(ebayStatusProvider).valueOrNull?.env;
          final activeWatchers = watchers.where((w) => w.active).toList();
          final sections = [
            for (final watcher in activeWatchers)
              _WatcherDealSection(
                watcher: watcher,
                feed: buildDealFeed(
                  deals: items.where((deal) => deal.watcherId == watcher.id).toList(),
                  watchers: [watcher],
                  catalog: catalog,
                  ebayEnv: ebayEnv,
                ),
              ),
          ];
          final hasContent = sections.any(
            (section) => section.feed.matches.isNotEmpty || section.feed.missingStores.isNotEmpty,
          );
          if (!hasContent) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  watchers.isNotEmpty && activeWatchers.isEmpty
                      ? 'All your watchers are inactive. Activate one on the home screen to see its deals.'
                      : 'No deals yet. Create a watcher and scan to fill this board.',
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
                for (var i = 0; i < sections.length; i++) ...[
                  if (i > 0) const SizedBox(height: 20),
                  _WatcherDealsBlock(
                    section: sections[i],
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

class _WatcherDealSection {
  const _WatcherDealSection({required this.watcher, required this.feed});

  final Watcher watcher;
  final DealFeed feed;
}

class _WatcherDealsBlock extends StatelessWidget {
  const _WatcherDealsBlock({
    required this.section,
    required this.onTapDeal,
  });

  final _WatcherDealSection section;
  final void Function(Deal deal) onTapDeal;

  @override
  Widget build(BuildContext context) {
    final feed = section.feed;
    if (feed.matches.isEmpty && feed.missingStores.isEmpty) {
      return const SizedBox.shrink();
    }

    return WatcherDealsPanel(
      watcher: section.watcher,
      feed: feed,
      onTapDeal: onTapDeal,
    );
  }
}
