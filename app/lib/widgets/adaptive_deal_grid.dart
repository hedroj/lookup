import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/deal.dart';
import 'deal_card.dart';

class AdaptiveDealGrid extends StatelessWidget {
  const AdaptiveDealGrid({
    super.key,
    required this.deals,
    this.minTileWidth = 280,
    this.spacing = 10,
    this.showWatcherLabel = false,
    this.onTapDeal,
  });

  final List<Deal> deals;
  final double minTileWidth;
  final double spacing;
  final bool showWatcherLabel;
  final void Function(Deal deal)? onTapDeal;

  @override
  Widget build(BuildContext context) {
    if (deals.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final columns = math.max(1, (maxW / minTileWidth).floor());
        final tileW = columns == 1 ? maxW : (maxW - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final deal in deals)
              SizedBox(
                width: tileW,
                child: DealCard(
                  deal: deal,
                  showWatcherLabel: showWatcherLabel,
                  onTap: onTapDeal == null || deal.isEmpty ? null : () => onTapDeal!(deal),
                ),
              ),
          ],
        );
      },
    );
  }
}
