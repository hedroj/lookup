class Watcher {
  const Watcher({
    required this.id,
    required this.query,
    required this.maxPrice,
    required this.minDiscountPercent,
    required this.storeIds,
    required this.active,
    required this.createdAt,
    required this.dealCount,
    this.matchMode = 'anyKeyword',
    this.lastScannedAt,
  });

  final String id;
  final String query;
  final String matchMode;
  final double? maxPrice;
  final double minDiscountPercent;
  final List<String> storeIds;
  final bool active;
  final DateTime createdAt;
  final DateTime? lastScannedAt;
  final int dealCount;

  bool get isFullSentence => matchMode == 'fullSentence';

  Watcher copyWith({
    String? query,
    String? matchMode,
    double? maxPrice,
    bool clearMaxPrice = false,
    double? minDiscountPercent,
    List<String>? storeIds,
    bool? active,
    int? dealCount,
  }) {
    return Watcher(
      id: id,
      query: query ?? this.query,
      matchMode: matchMode ?? this.matchMode,
      maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
      minDiscountPercent: minDiscountPercent ?? this.minDiscountPercent,
      storeIds: storeIds ?? this.storeIds,
      active: active ?? this.active,
      createdAt: createdAt,
      lastScannedAt: lastScannedAt,
      dealCount: dealCount ?? this.dealCount,
    );
  }

  factory Watcher.fromJson(Map<String, dynamic> json) {
    return Watcher(
      id: json['id'] as String,
      query: json['query'] as String,
      matchMode: json['matchMode'] as String? ?? 'anyKeyword',
      maxPrice: (json['maxPrice'] as num?)?.toDouble(),
      minDiscountPercent: (json['minDiscountPercent'] as num?)?.toDouble() ?? 0,
      storeIds: (json['storeIds'] as List<dynamic>? ?? const []).cast<String>(),
      active: json['active'] as bool? ?? true,
      createdAt: DateTime.parse(json['createdAt'] as String),
      lastScannedAt: DateTime.tryParse(json['lastScannedAt'] as String? ?? ''),
      dealCount: json['dealCount'] as int? ?? 0,
    );
  }
}

class WatcherDraft {
  const WatcherDraft({
    required this.query,
    this.matchMode = 'fullSentence',
    this.maxPrice,
    this.minDiscountPercent = 15,
    this.storeIds = const [],
    this.active = true,
  });

  factory WatcherDraft.fromWatcher(Watcher watcher) => WatcherDraft(
        query: watcher.query,
        matchMode: watcher.matchMode,
        maxPrice: watcher.maxPrice,
        minDiscountPercent: watcher.minDiscountPercent,
        storeIds: watcher.storeIds,
        active: watcher.active,
      );

  final String query;
  final String matchMode;
  final double? maxPrice;
  final double minDiscountPercent;
  final List<String> storeIds;
  final bool active;

  Map<String, dynamic> toJson() => {
        'query': query,
        'matchMode': matchMode,
        'maxPrice': maxPrice,
        'minDiscountPercent': minDiscountPercent,
        'storeIds': storeIds,
        'active': active,
      };
}
