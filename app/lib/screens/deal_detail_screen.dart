import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/deal.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../utils/user_errors.dart';
import '../widgets/deal_card.dart';

class DealDetailScreen extends ConsumerWidget {
  const DealDetailScreen({super.key, required this.dealId});

  final String dealId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deal = ref.watch(dealByIdProvider(dealId));
    final currency = NumberFormat.currency(symbol: '\$');

    if (deal == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              'This deal is no longer in your results. It may have ended or changed price.',
              textAlign: TextAlign.center,
              style: TextStyle(color: lookupMuted, height: 1.4),
            ),
          ),
        ),
      );
    }

    if (deal.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(deal.storeName)),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Text(
              'No listings from ${deal.storeName}',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
            ),
            if (deal.ebayEnv != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: EbayEnvBadge(env: deal.ebayEnv!),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              deal.emptyReason.isEmpty
                  ? 'Nothing matched this watcher.'
                  : deal.emptyReason,
              style: const TextStyle(color: lookupMuted, height: 1.45, fontSize: 16),
            ),
            const SizedBox(height: 16),
            Text(
              deal.criteriaLabel,
              style: const TextStyle(color: lookupLime, fontWeight: FontWeight.w700, height: 1.4),
            ),
            const SizedBox(height: 28),
            FilledButton.icon(
              onPressed: () => launchUrl(
                Uri.parse(deal.url),
                mode: LaunchMode.externalApplication,
              ),
              icon: const Icon(Icons.open_in_new),
              label: Text('Search ${deal.storeName}'),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(deal.storeName)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          if (deal.isBest)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: lookupLime.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Best match for this watcher',
                style: TextStyle(color: lookupLime, fontWeight: FontWeight.w800),
              ),
            ),
          const SizedBox(height: 16),
          if (deal.galleryImages.isNotEmpty) ...[
            DealPhotoGallery(
              images: deal.galleryImages,
              storeName: deal.storeName,
              storeId: deal.storeId,
            ),
            const SizedBox(height: 16),
          ],
          Text(
            deal.title,
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
          ),
          const SizedBox(height: 8),
          Text(
            'Watcher · ${deal.watcherQuery}',
            style: const TextStyle(color: lookupMuted),
          ),
          const SizedBox(height: 24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                currency.format(deal.currentPrice),
                style: const TextStyle(
                  color: lookupMint,
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  currency.format(deal.originalPrice),
                  style: const TextStyle(
                    color: lookupMuted,
                    fontSize: 18,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (deal.condition.isNotEmpty ||
              deal.displayShippingLabel.isNotEmpty ||
              deal.bestOffer) ...[
            DealFacts(deal: deal),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Chip(label: '${deal.discountPercent.round()}% off', color: lookupGold),
              _Chip(label: 'Score ${deal.score.round()}', color: lookupLime),
              _Chip(label: deal.storeDomain, color: lookupMuted),
              if (deal.ebayEnv != null) EbayEnvBadge(env: deal.ebayEnv!),
            ],
          ),
          const SizedBox(height: 28),
          Text(
            deal.ebayEnv != null
                ? 'Live eBay listing. Opening the store takes you to this item.'
                : deal.storeId == 'etsy'
                    ? 'Live Etsy listing. Opening the store takes you to this item.'
                    : deal.isFromGoogleShopping
                        ? 'Found through Google Shopping ${deal.checkedAgo(DateTime.now())}. '
                            'The price may have changed since, so check it at the store.'
                        : 'Opening the store takes you to this item.',
            style: const TextStyle(color: lookupMuted, height: 1.45),
          ),
          const SizedBox(height: 24),
          _OpenStoreButton(deal: deal),
        ],
      ),
    );
  }
}

class _OpenStoreButton extends ConsumerStatefulWidget {
  const _OpenStoreButton({required this.deal});

  final Deal deal;

  @override
  ConsumerState<_OpenStoreButton> createState() => _OpenStoreButtonState();
}

class _OpenStoreButtonState extends ConsumerState<_OpenStoreButton> {
  bool _opening = false;

  Future<void> _open() async {
    final deal = widget.deal;
    var url = deal.url;
    if (deal.isFromGoogleShopping) {
      setState(() => _opening = true);
      try {
        url = await ref.read(apiProvider)!.storeLink(deal.id);
      } catch (e, st) {
        // The Google page still leads to the store.
        logAppError('store-link', e, st);
      }
      if (!mounted) return;
      setState(() => _opening = false);
    }
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: _opening ? null : _open,
      icon: const Icon(Icons.open_in_new),
      label: Text(_opening ? 'Finding the store page…' : 'Open ${widget.deal.storeName}'),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }
}
