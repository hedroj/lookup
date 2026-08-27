import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/store.dart';
import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import '../widgets/adaptive_deal_grid.dart';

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
    final feed = buildDealFeed(
      deals: dealItems,
      watchers: watcherItems,
      catalog: catalog,
      ebayEnv: ebayEnv,
    );
    final monitored = catalog.where((s) => s.monitored).length;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          color: lookupLime,
          onRefresh: () async {
            await ref.read(catalogProvider.notifier).refresh();
            await ref.read(watchersProvider.notifier).refresh();
            await ref.read(dealsProvider.notifier).refresh();
            await ref.read(alertsProvider.notifier).refresh();
            ref.invalidate(ebayStatusProvider);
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
                deals: feed.matches.length,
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
                  error: (e, _) => Text('Could not load watchers: $e'),
                  data: (items) {
                    if (items.isEmpty) {
                      return const Text(
                        'No watchers yet.',
                        style: TextStyle(color: lookupMuted),
                      );
                    }
                    return Column(
                      children: [
                        for (final watcher in items)
                          _HomeWatcherCard(watcher: watcher, catalog: catalog),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
              _Section(
                title: 'Best deals',
                trailing: TextButton(
                  onPressed: () => context.go('/deals'),
                  child: const Text('See all'),
                ),
                child: deals.when(
                  loading: () => const _BoxLoader(),
                  error: (e, _) => Text('Could not load deals: $e'),
                  data: (_) {
                    final top = feed.matches.take(4).toList();
                    final missing = feed.missingStores.take(3).toList();
                    if (top.isEmpty && missing.isEmpty) {
                      return const Text(
                        'Run a scan to fill this feed.',
                        style: TextStyle(color: lookupMuted),
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdaptiveDealGrid(
                          deals: top,
                          onTapDeal: (deal) => context.push('/deals/${deal.id}'),
                        ),
                        if (missing.isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.only(top: 12, bottom: 8),
                            child: Text(
                              'No listings from these stores',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                          AdaptiveDealGrid(deals: missing),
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

class _HomeWatcherCard extends ConsumerStatefulWidget {
  const _HomeWatcherCard({required this.watcher, required this.catalog});

  final Watcher watcher;
  final List<Store> catalog;

  @override
  ConsumerState<_HomeWatcherCard> createState() => _HomeWatcherCardState();
}

class _HomeWatcherCardState extends ConsumerState<_HomeWatcherCard> {
  double? _draftOff;
  bool _busy = false;

  double get _off {
    final raw = _draftOff ?? widget.watcher.minDiscountPercent;
    return raw.clamp(0, 70);
  }

  Future<void> _commit(double value) async {
    if (_busy) return;
    if (value.round() == widget.watcher.minDiscountPercent.round()) {
      setState(() => _draftOff = null);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(watchersProvider.notifier).setMinDiscount(widget.watcher.id, value);
      if (!mounted) return;
      final before = ref.read(alertsProvider).valueOrNull ?? const [];
      await ref.read(watchersProvider.notifier).scan(widget.watcher.id);
      if (!mounted) return;
      await announceBestDeals(ref, before);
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
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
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
                  tooltip: 'Scan now',
                  onPressed: _busy
                      ? null
                      : () async {
                          final before = ref.read(alertsProvider).valueOrNull ?? const [];
                          await ref.read(watchersProvider.notifier).scan(watcher.id);
                          if (!context.mounted) return;
                          await announceBestDeals(ref, before);
                        },
                  icon: Icon(Icons.radar, color: _busy ? lookupMuted : lookupLime),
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
                  if (_busy) ...[
                    const SizedBox(width: 8),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: lookupLime),
                    ),
                  ],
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
              onChanged: _busy ? null : (v) => setState(() => _draftOff = v),
              onChangeEnd: _busy ? null : _commit,
            ),
          ],
        ),
      ),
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
