class Store {
  const Store({
    required this.id,
    required this.name,
    required this.domain,
    required this.category,
    required this.departments,
    required this.url,
    required this.region,
    required this.countries,
    required this.scope,
    required this.monitored,
    required this.initials,
  });

  final String id;
  final String name;
  final String domain;
  final String category;
  final List<String> departments;
  final String url;
  final String region;
  final List<String> countries;
  final String scope;
  final bool monitored;
  final String initials;

  bool get isGlobal => scope == 'global' || countries.contains('*');

  Store copyWith({bool? monitored}) {
    return Store(
      id: id,
      name: name,
      domain: domain,
      category: category,
      departments: departments,
      url: url,
      region: region,
      countries: countries,
      scope: scope,
      monitored: monitored ?? this.monitored,
      initials: initials,
    );
  }

  factory Store.fromJson(Map<String, dynamic> json) {
    return Store(
      id: json['id'] as String,
      name: json['name'] as String,
      domain: json['domain'] as String,
      category: json['category'] as String,
      departments: (json['departments'] as List<dynamic>).cast<String>(),
      url: json['url'] as String,
      region: json['region'] as String,
      countries: (json['countries'] as List<dynamic>? ?? const []).cast<String>(),
      scope: json['scope'] as String? ?? 'local',
      monitored: json['monitored'] as bool? ?? false,
      initials: json['initials'] as String? ?? 'ST',
    );
  }
}

class CountryOption {
  const CountryOption({required this.code, required this.name});

  final String code;
  final String name;

  factory CountryOption.fromJson(Map<String, dynamic> json) {
    return CountryOption(
      code: json['code'] as String,
      name: json['name'] as String,
    );
  }
}

class EbayStatus {
  const EbayStatus({
    required this.env,
    required this.usingSandbox,
    required this.configured,
  });

  final String env;
  final bool usingSandbox;
  final bool configured;

  factory EbayStatus.fromJson(Map<String, dynamic> json) {
    final env = (json['env'] as String? ?? 'sandbox').toLowerCase();
    final normalized = env == 'production' ? 'production' : 'sandbox';
    return EbayStatus(
      env: normalized,
      usingSandbox: json['usingSandbox'] as bool? ?? normalized == 'sandbox',
      configured: json['configured'] as bool? ?? false,
    );
  }
}
