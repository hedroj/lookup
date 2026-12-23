import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/watcher.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/user_errors.dart';
import '../widgets/async_error_view.dart';

enum _Filter { all, active, inactive }

/// Every watcher, active or not. Tapping one opens its editor.
class WatchersScreen extends ConsumerStatefulWidget {
  const WatchersScreen({super.key});

  @override
  ConsumerState<WatchersScreen> createState() => _WatchersScreenState();
}

class _WatchersScreenState extends ConsumerState<WatchersScreen> {
  _Filter _filter = _Filter.all;

  @override
  Widget build(BuildContext context) {
    final watchers = ref.watch(watchersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Watchers')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: lookupLime,
        foregroundColor: lookupOnLime,
        onPressed: () => context.push('/watchers/new'),
        icon: const Icon(Icons.add),
        label: const Text('Watcher'),
      ),
      body: watchers.when(
        loading: () => const Center(child: CircularProgressIndicator(color: lookupLime)),
        error: (e, st) {
          logAppError('watchers', e, st);
          return AsyncErrorView(
            error: e,
            title: "Couldn't load watchers.",
            onRetry: () => ref.read(watchersProvider.notifier).refresh(),
          );
        },
        data: _list,
      ),
    );
  }

  Widget _list(List<Watcher> all) {
    final active = all.where((w) => w.active).toList();
    final inactive = all.where((w) => !w.active).toList();
    final shown = switch (_filter) {
      _Filter.all => all,
      _Filter.active => active,
      _Filter.inactive => inactive,
    };
    return RefreshIndicator(
      color: lookupLime,
      onRefresh: () => ref.read(watchersProvider.notifier).refresh(),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (filter, label) in [
                (_Filter.all, 'All (${all.length})'),
                (_Filter.active, 'Active (${active.length})'),
                (_Filter.inactive, 'Inactive (${inactive.length})'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == filter,
                  showCheckmark: false,
                  selectedColor: lookupLime,
                  side: BorderSide(color: _filter == filter ? lookupLime : lookupLine),
                  labelStyle: TextStyle(
                    color: _filter == filter ? lookupOnLime : lookupInk,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => setState(() => _filter = filter),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                switch (_filter) {
                  _Filter.all => 'No watchers yet.',
                  _Filter.active => 'No active watchers.',
                  _Filter.inactive => 'No inactive watchers.',
                },
                textAlign: TextAlign.center,
                style: const TextStyle(color: lookupMuted),
              ),
            ),
          for (final watcher in shown) ...[
            _WatcherTile(watcher: watcher),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _WatcherTile extends StatelessWidget {
  const _WatcherTile({required this.watcher});

  final Watcher watcher;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => context.push('/watchers/${watcher.id}/edit'),
        title: Text(
          watcher.query,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: watcher.active ? lookupInk : lookupMuted,
          ),
        ),
        subtitle: Text(
          [
            watcher.isFullSentence ? 'Full sentence' : 'Any keyword',
            if (watcher.maxPrice != null) 'Max \$${watcher.maxPrice!.toStringAsFixed(0)}',
            'Min ${watcher.minDiscountPercent.round()}% off',
          ].join(' · '),
          style: const TextStyle(color: lookupMuted, fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              watcher.active ? 'Active' : 'Inactive',
              style: TextStyle(
                color: watcher.active ? lookupLime : lookupMuted,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, color: lookupMuted),
          ],
        ),
      ),
    );
  }
}
