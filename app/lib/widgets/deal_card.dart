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

  @override
  Widget build(BuildContext context) {
    if (deal.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _StoreMark(name: deal.storeName, id: deal.storeId),
              const SizedBox(width: 14),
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
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        if (deal.ebayEnv != null) EbayEnvBadge(env: deal.ebayEnv!),
                      ],
                    ),
                    if (showWatcherLabel && deal.watcherQuery.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Watcher · ${deal.watcherQuery}',
                        style: const TextStyle(
                          color: lookupLime,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      'No listings from ${deal.storeName}',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, height: 1.25),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      deal.emptyReason.isEmpty
                          ? 'Nothing matched ${deal.criteriaLabel}.'
                          : deal.emptyReason,
                      style: const TextStyle(color: lookupMuted, height: 1.4, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      deal.criteriaLabel,
                      style: const TextStyle(color: lookupLime, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 168,
              width: double.infinity,
              child: deal.imageUrl.isEmpty
                  ? ColoredBox(
                      color: lookupLine,
                      child: Center(
                        child: _StoreMark(name: deal.storeName, id: deal.storeId, radius: 28),
                      ),
                    )
                  : NetworkPhoto(
                      url: deal.imageUrl,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: 168,
                      error: ColoredBox(
                        color: lookupLine,
                        child: Center(
                          child: _StoreMark(name: deal.storeName, id: deal.storeId, radius: 28),
                        ),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          deal.storeName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: lookupMuted,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      if (deal.ebayEnv != null) ...[
                        EbayEnvBadge(env: deal.ebayEnv!),
                        const SizedBox(width: 6),
                      ],
                      if (deal.isBest)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: lookupLime,
                            borderRadius: BorderRadius.circular(20),
                          ),
                            child: const Text(
                              'BEST DEAL',
                            style: TextStyle(
                              color: lookupOnLime,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (showWatcherLabel && deal.watcherQuery.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Watcher · ${deal.watcherQuery}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: lookupLime,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Text(
                    deal.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                  if (deal.condition.isNotEmpty ||
                      deal.displayShippingLabel.isNotEmpty ||
                      deal.bestOffer) ...[
                    const SizedBox(height: 8),
                    DealFacts(deal: deal),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _currency.format(deal.currentPrice),
                        style: const TextStyle(
                          color: lookupMint,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _currency.format(deal.originalPrice),
                        style: const TextStyle(
                          color: lookupMuted,
                          fontSize: 13,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: lookupGold,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${deal.discountPercent.round()}% off',
                          style: const TextStyle(
                            color: lookupOnLime,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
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

class DealFacts extends StatelessWidget {
  const DealFacts({super.key, required this.deal});

  final Deal deal;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        if (deal.condition.isNotEmpty) DealFactChip(label: deal.condition, color: lookupInk),
        if (deal.displayShippingLabel.isNotEmpty)
          DealFactChip(
            label: deal.displayShippingLabel,
            color: deal.shippingIsCaution ? lookupInk : lookupLime,
          ),
        if (deal.bestOffer) const DealFactChip(label: 'Best Offer', color: lookupGold),
      ],
    );
  }
}

class DealFactChip extends StatelessWidget {
  const DealFactChip({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}

class EbayEnvBadge extends StatelessWidget {
  const EbayEnvBadge({super.key, required this.env});

  final String env;

  @override
  Widget build(BuildContext context) {
    final production = env.toLowerCase() == 'production';
    final color = production ? lookupLime : lookupGold;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color),
      ),
      child: Text(
        production ? 'PRODUCTION' : 'SANDBOX',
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
