import 'store.dart';
import 'watcher.dart';

String sanitizeShippingLabel(String label, double itemPrice) {
  final text = label.trim();
  if (text.isEmpty) return '';
  final match = RegExp(
    r'^\$?\s*(\d+(?:\.\d+)?)\s+shipping$',
    caseSensitive: false,
  ).firstMatch(text.replaceAll(',', ''));
  if (match == null) return text;
  final amount = double.tryParse(match.group(1)!) ?? 0;
  if ((itemPrice > 0 && amount >= itemPrice) || amount >= 200) {
    return 'Freight shipping';
  }
  return text;
}

/// Store id for results that come from many retailers at once.
const googleShoppingStoreId = 'google-shopping';

class Deal {
  const Deal({
    required this.id,
    required this.watcherId,
    required this.watcherQuery,
    required this.storeId,
    required this.storeName,
    required this.storeDomain,
    required this.title,
    required this.url,
    required this.imageUrl,
    required this.currentPrice,
    required this.originalPrice,
    required this.discountPercent,
    required this.score,
    required this.isBest,
    required this.foundAt,
    this.isEmpty = false,
    this.emptyReason = '',
    this.maxPrice,
    this.minDiscountPercent = 0,
    this.matchEither = false,
    this.minPrice,
    this.ebayEnv,
    this.condition = '',
    this.shippingLabel = '',
    this.bestOffer = false,
    this.extraImageUrls = const [],
  });

  final String id;
  final String watcherId;
  final String watcherQuery;
  final String storeId;
  final String storeName;
  final String storeDomain;
  final String title;
  final String url;
  final String imageUrl;
  final double currentPrice;
  final double originalPrice;
  final double discountPercent;
  final double score;
  final bool isBest;
  final DateTime foundAt;
  final bool isEmpty;
  final String emptyReason;
  final double? maxPrice;
  final double minDiscountPercent;
  final bool matchEither;
  final double? minPrice;
  final String? ebayEnv;
  final String condition;
  final String shippingLabel;
  final bool bestOffer;
  final List<String> extraImageUrls;

  List<String> get galleryImages {
    final urls = <String>[];
    final seen = <String>{};
    for (final url in [imageUrl, ...extraImageUrls]) {
      if (url.isEmpty || !seen.add(url)) continue;
      urls.add(url);
    }
    return urls;
  }

  /// When the price was last checked, such as "3 days ago".
  String checkedAgo(DateTime now) {
    final age = now.difference(foundAt);
    String ago(int count, String unit) => '$count $unit${count == 1 ? '' : 's'} ago';
    if (age.inDays > 0) return ago(age.inDays, 'day');
    if (age.inHours > 0) return ago(age.inHours, 'hour');
    return 'less than an hour ago';
  }

  /// Google Shopping searches are limited, so its prices can be days old.
  bool isOldPrice(DateTime now) =>
      isFromGoogleShopping && !isEmpty && now.difference(foundAt).inDays > 0;

  bool get isFromGoogleShopping => storeId == googleShoppingStoreId;

  String get displayShippingLabel => sanitizeShippingLabel(shippingLabel, currentPrice);

  bool get shippingIsCaution {
    final text = displayShippingLabel.toLowerCase();
    return text.contains('freight') || text.contains('does not ship');
  }

  String get criteriaLabel {
    final max = maxPrice == null ? 'No max price' : 'Max ${priceText(maxPrice!)}';
    final item = watcherQuery.isEmpty ? 'Item: (none)' : 'Item: "$watcherQuery"';
    final off = '${minDiscountPercent.round()}% off';
    final either = eitherIsEnough(
      matchEither: matchEither,
      maxPrice: maxPrice,
      minDiscountPercent: minDiscountPercent,
    );
    final min = minPrice == null ? '' : ' · Min ${priceText(minPrice!)}';
    return either ? '$item$min · $max or min $off' : '$item$min · $max · Min $off';
  }

    factory Deal.fromJson(Map<String, dynamic> json) {
    final currentPrice = (json['currentPrice'] as num?)?.toDouble() ?? 0;
    return Deal(
      id: json['id'] as String,
      watcherId: json['watcherId'] as String,
      watcherQuery: json['watcherQuery'] as String? ?? '',
      storeId: json['storeId'] as String,
      storeName: json['storeName'] as String? ?? '',
      storeDomain: json['storeDomain'] as String? ?? '',
      title: json['title'] as String,
      url: json['url'] as String,
      imageUrl: json['imageUrl'] as String? ?? '',
      currentPrice: currentPrice,
      originalPrice: (json['originalPrice'] as num?)?.toDouble() ?? 0,
      discountPercent: (json['discountPercent'] as num?)?.toDouble() ?? 0,
      score: (json['score'] as num?)?.toDouble() ?? 0,
      isBest: json['isBest'] as bool? ?? false,
      isEmpty: json['isEmpty'] as bool? ?? false,
      emptyReason: json['emptyReason'] as String? ?? '',
      maxPrice: (json['maxPrice'] as num?)?.toDouble(),
      minDiscountPercent: (json['minDiscountPercent'] as num?)?.toDouble() ?? 0,
      matchEither: json['matchEither'] as bool? ?? false,
      minPrice: (json['minPrice'] as num?)?.toDouble(),
      ebayEnv: json['ebayEnv'] as String?,
      condition: json['condition'] as String? ?? '',
      shippingLabel: sanitizeShippingLabel(
        json['shippingLabel'] as String? ?? '',
        currentPrice,
      ),
      bestOffer: json['bestOffer'] as bool? ?? false,
      extraImageUrls: (json['extraImageUrls'] as List<dynamic>? ?? const [])
          .map((item) => item.toString())
          .where((url) => url.isNotEmpty)
          .toList(),
      foundAt: DateTime.parse(json['foundAt'] as String),
    );
  }

  factory Deal.emptyForStore({
    required Watcher watcher,
    required Store store,
    required bool scanned,
    String? ebayEnv,
  }) {
    return Deal(
      id: 'missing-${watcher.id}-${store.id}',
      watcherId: watcher.id,
      watcherQuery: watcher.query,
      storeId: store.id,
      storeName: store.name,
      storeDomain: store.domain,
      title: 'No listings from ${store.name}',
      url: store.url,
      imageUrl: '',
      currentPrice: 0,
      originalPrice: 0,
      discountPercent: 0,
      score: -100,
      isBest: false,
      isEmpty: true,
      emptyReason: scanned
          ? '${store.name} had no listings that matched this watcher.'
          : 'Not scanned yet. Scan to search ${store.name}.',
      maxPrice: watcher.maxPrice,
      minDiscountPercent: watcher.minDiscountPercent,
      matchEither: watcher.matchEither,
      minPrice: watcher.minPrice,
      ebayEnv: ebayEnv,
      foundAt: DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

class ScanResult {
  const ScanResult({
    required this.watcherId,
    required this.dealsFound,
    required this.notificationsCreated,
    required this.deals,
  });

  final String watcherId;
  final int dealsFound;
  final int notificationsCreated;
  final List<Deal> deals;

  factory ScanResult.fromJson(Map<String, dynamic> json) {
    return ScanResult(
      watcherId: json['watcherId'] as String,
      dealsFound: json['dealsFound'] as int? ?? 0,
      notificationsCreated: json['notificationsCreated'] as int? ?? 0,
      deals: (json['deals'] as List<dynamic>? ?? [])
          .map((item) => Deal.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}