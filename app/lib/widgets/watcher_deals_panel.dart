import 'package:flutter/material.dart';

import '../models/deal.dart';
import '../models/watcher.dart';
import '../theme/app_theme.dart';
import '../utils/deal_feed.dart';
import 'adaptive_deal_grid.dart';

class WatcherDealsPanel extends StatelessWidget {
  const WatcherDealsPanel({
    super.key,
    required this.watcher,
    required this.feed,
    this.onTapDeal,
    this.showHeader = true,
  });

  final Watcher watcher;
  final DealFeed feed;
  final void Function(Deal deal)? onTapDeal;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    if (feed.matches.isEmpty && feed.missingStores.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showHeader) ...[
          Text(
            watcher.query,
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
          ),
          const SizedBox(height: 4),
          Text(
            [
              watcher.isFullSentence ? 'Full sentence' : 'Any keyword',
              if (watcher.maxPrice != null) 'Max \$${watcher.maxPrice!.toStringAsFixed(0)}',
              'Min ${watcher.minDiscountPercent.round()}% off',
            ].join(' · '),
            style: const TextStyle(color: lookupMuted, fontSize: 12, height: 1.35),
          ),
        ],
        if (feed.matches.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text(
            'Matches',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 8),
          AdaptiveDealGrid(
            deals: feed.matches,
            onTapDeal: onTapDeal,
          ),
        ],
        if (feed.missingStores.isNotEmpty) ...[
          SizedBox(height: feed.matches.isEmpty ? 12 : 16),
          const Text(
            'No listings from these stores',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
          const SizedBox(height: 8),
          AdaptiveDealGrid(deals: feed.missingStores),
        ],
      ],
    );
  }
}
