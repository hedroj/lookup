import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/deal.dart';
import '../theme/app_theme.dart';
import 'network_photo.dart';

final _currency = NumberFormat.currency(symbol: '\$');

class DealCard extends StatelessWidget {
  const DealCard({
    super.key,
    required this.deal,
    this.showWatcherLabel = false,
    this.onTap,
  });

  final Deal deal;
  final bool showWatcherLabel;
  final VoidCallback? onTap;

  static const _thumbSize = 76.0;

  @override
  Widget build(BuildContext context) {
    if (deal.isEmpty) {
      return _EmptyDealCard(deal: deal, showWatcherLabel: showWatcherLabel);
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _DealThumbFrame(
                deal: deal,
                size: _thumbSize,
                showDiscountBadge: deal.discountPercent > 0,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DealCardMetaRow(deal: deal),
                    if (showWatcherLabel && deal.watcherQuery.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        deal.watcherQuery,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: lookupLime,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      deal.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                        letterSpacing: -0.1,
                      ),
                    ),
                    if (deal.condition.isNotEmpty ||
                        deal.displayShippingLabel.isNotEmpty ||
                        deal.bestOffer) ...[
                      const SizedBox(height: 6),
                      DealFacts(deal: deal, compact: true),
                    ],
                    const SizedBox(height: 8),
                    _DealPriceRow(deal: deal),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDealCard extends StatelessWidget {
  const _EmptyDealCard({required this.deal, required this.showWatcherLabel});

  final Deal deal;
  final bool showWatcherLabel;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _StoreMark(name: deal.storeName, id: deal.storeId, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          deal.storeName,
                          style: const TextStyle(
                            color: lookupMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.35,
                          ),
                        ),
                      ),
                      if (deal.ebayEnv != null) EbayEnvBadge(env: deal.ebayEnv!),
                    ],
                  ),
                  if (showWatcherLabel && deal.watcherQuery.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      deal.watcherQuery,
                      style: const TextStyle(
                        color: lookupLime,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  const Text(
                    'No listings',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, height: 1.25),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    deal.emptyReason.isEmpty
                        ? 'Nothing matched ${deal.criteriaLabel}.'
                        : deal.emptyReason,
                    style: const TextStyle(color: lookupMuted, height: 1.35, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    deal.criteriaLabel,
                    style: const TextStyle(color: lookupLime, fontWeight: FontWeight.w700, fontSize: 11),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DealThumbFrame extends StatelessWidget {
  const _DealThumbFrame({
    required this.deal,
    required this.size,
    this.showDiscountBadge = false,
  });

  final Deal deal;
  final double size;
  final bool showDiscountBadge;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: lookupLine),
              color: lookupLine,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: deal.imageUrl.isEmpty
                  ? Center(
                      child: _StoreMark(name: deal.storeName, id: deal.storeId, radius: 16),
                    )
                  : NetworkPhoto(
                      url: deal.imageUrl,
                      fit: BoxFit.cover,
                      width: size,
                      height: size,
                      error: Center(
                        child: _StoreMark(name: deal.storeName, id: deal.storeId, radius: 16),
                      ),
                    ),
            ),
          ),
          if (showDiscountBadge)
            Positioned(
              top: -4,
              right: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: lookupGold,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: lookupCard, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: lookupInk.withValues(alpha: 0.12),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  '-${deal.discountPercent.round()}%',
                  style: const TextStyle(
                    color: lookupOnLime,
                    fontWeight: FontWeight.w900,
                    fontSize: 9,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DealCardMetaRow extends StatelessWidget {
  const _DealCardMetaRow({required this.deal});

  final Deal deal;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return Row(
      children: [
        Expanded(
          child: Text(
            [
              deal.storeName.toUpperCase(),
              if (deal.isOldPrice(now)) 'Checked ${deal.checkedAgo(now)}',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: lookupMuted,
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.55,
            ),
          ),
        ),
        if (deal.ebayEnv != null) ...[
          EbayEnvBadge(env: deal.ebayEnv!),
          const SizedBox(width: 4),
        ],
        if (deal.isBest) const _BestDealPill(),
      ],
    );
  }
}

class _BestDealPill extends StatelessWidget {
  const _BestDealPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: lookupLime.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: lookupLime.withValues(alpha: 0.35)),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 11, color: lookupLime),
          SizedBox(width: 2),
          Text(
            'BEST',
            style: TextStyle(
              color: lookupLime,
              fontSize: 9,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}

class _DealPriceRow extends StatelessWidget {
  const _DealPriceRow({required this.deal});

  final Deal deal;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          _currency.format(deal.currentPrice),
          style: const TextStyle(
            color: lookupMint,
            fontSize: 16,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(width: 6),
        if (deal.originalPrice > deal.currentPrice)
          Text(
            _currency.format(deal.originalPrice),
            style: const TextStyle(
              color: lookupMuted,
              fontSize: 11,
              decoration: TextDecoration.lineThrough,
              fontWeight: FontWeight.w500,
            ),
          ),
        const Spacer(),
        if (deal.discountPercent > 0)
          Text(
            '${deal.discountPercent.round()}% off',
            style: const TextStyle(
              color: lookupGold,
              fontWeight: FontWeight.w800,
              fontSize: 11,
            ),
          ),
      ],
    );
  }
}

class DealFacts extends StatelessWidget {
  const DealFacts({super.key, required this.deal, this.compact = false});

  final Deal deal;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final chipSize = compact ? 10.0 : 12.0;
    final padding = compact
        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 2)
        : const EdgeInsets.symmetric(horizontal: 8, vertical: 4);
    return Wrap(
      spacing: compact ? 4 : 6,
      runSpacing: compact ? 4 : 6,
      children: [
        if (deal.condition.isNotEmpty)
          DealFactChip(label: deal.condition, color: lookupInk, fontSize: chipSize, padding: padding),
        if (deal.displayShippingLabel.isNotEmpty)
          DealFactChip(
            label: deal.displayShippingLabel,
            color: deal.shippingIsCaution ? lookupInk : lookupLime,
            fontSize: chipSize,
            padding: padding,
          ),
        if (deal.bestOffer)
          DealFactChip(label: 'Best Offer', color: lookupGold, fontSize: chipSize, padding: padding),
      ],
    );
  }
}

class DealFactChip extends StatelessWidget {
  const DealFactChip({
    super.key,
    required this.label,
    required this.color,
    this.fontSize = 12,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });

  final String label;
  final Color color;
  final double fontSize;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(compactRadius(fontSize)),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: fontSize),
      ),
    );
  }

  static double compactRadius(double fontSize) => fontSize <= 10 ? 5 : 20;
}

class EbayEnvBadge extends StatelessWidget {
  const EbayEnvBadge({super.key, required this.env});

  final String env;

  @override
  Widget build(BuildContext context) {
    final production = env.toLowerCase() == 'production';
    if (production) return const SizedBox.shrink();
    final color = lookupGold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        'SANDBOX',
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class DealThumb extends StatelessWidget {
  const DealThumb({
    super.key,
    required this.imageUrl,
    required this.storeName,
    required this.storeId,
    this.size = 72,
    this.radius = 14,
  });

  final String imageUrl;
  final String storeName;
  final String storeId;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final fallback = _StoreMark(name: storeName, id: storeId, radius: size / 2);
    if (imageUrl.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: NetworkPhoto(
        url: imageUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        error: fallback,
      ),
    );
  }
}

class DealHeroImage extends StatelessWidget {
  const DealHeroImage({
    super.key,
    required this.imageUrl,
    required this.storeName,
    required this.storeId,
  });

  final String imageUrl;
  final String storeName;
  final String storeId;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty) {
      return const SizedBox.shrink();
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: NetworkPhoto(
          key: ValueKey(imageUrl),
          url: imageUrl,
          fit: BoxFit.cover,
          error: ColoredBox(
            color: lookupLine,
            child: Center(child: _StoreMark(name: storeName, id: storeId, radius: 28)),
          ),
        ),
      ),
    );
  }
}

class DealPhotoGallery extends StatefulWidget {
  const DealPhotoGallery({
    super.key,
    required this.images,
    required this.storeName,
    required this.storeId,
  });

  final List<String> images;
  final String storeName;
  final String storeId;

  @override
  State<DealPhotoGallery> createState() => _DealPhotoGalleryState();
}

class _DealPhotoGalleryState extends State<DealPhotoGallery> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final images = widget.images.where((url) => url.isNotEmpty).toList();
    if (images.isEmpty) return const SizedBox.shrink();
    final selected = _index.clamp(0, images.length - 1);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DealHeroImage(
          key: const ValueKey('deal-hero'),
          imageUrl: images[selected],
          storeName: widget.storeName,
          storeId: widget.storeId,
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 88,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: images.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final url = images[index];
                final isSelected = index == selected;
                return GestureDetector(
                  key: ValueKey('deal-thumb-$index'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _index = index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? lookupLime : lookupLine,
                        width: isSelected ? 2.5 : 1,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: NetworkPhoto(
                        url: url,
                        width: 84,
                        height: 84,
                        onTap: () => setState(() => _index = index),
                        error: ColoredBox(
                          color: lookupLine,
                          child: Center(
                            child: _StoreMark(name: widget.storeName, id: widget.storeId, radius: 16),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _StoreMark extends StatelessWidget {
  const _StoreMark({required this.name, required this.id, this.radius = 22});

  final String name;
  final String id;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = <Color>[
      const Color(0xFF0F766E),
      const Color(0xFF1D4ED8),
      const Color(0xFFDCA028),
      const Color(0xFF7C3AED),
      const Color(0xFFBE185D),
    ];
    final color = colors[id.hashCode.abs() % colors.length];
    final initials = name.isEmpty
        ? '?'
        : name.split(' ').where((p) => p.isNotEmpty).take(2).map((p) => p[0]).join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(
        initials.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: radius > 24 ? 16 : 14,
        ),
      ),
    );
  }
}
