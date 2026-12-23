import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/deal.dart';
import '../models/notification.dart';
import '../models/store.dart';
import '../models/watcher.dart';
import '../services/invite_access.dart';

String defaultBaseUrl() {
  const fromEnv = String.fromEnvironment('LOOKUP_API_URL');
  if (fromEnv.isNotEmpty) return fromEnv;
  if (kIsWeb) return 'http://127.0.0.1:8000';
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return 'http://10.0.2.2:8000';
    default:
      return 'http://127.0.0.1:8000';
  }
}

class LookupApi {
  LookupApi({required String userId, String? inviteKey, String? baseUrl, String? country})
      : _userId = userId,
        _country = country,
        _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl ?? defaultBaseUrl(),
            connectTimeout: const Duration(seconds: 12),
            receiveTimeout: const Duration(seconds: 20),
            headers: {
              if (inviteKey != null)
                'Authorization': 'Bearer $inviteKey'
              else
                'X-User-Id': userId,
              'Content-Type': 'application/json',
              if (country != null && country.isNotEmpty) 'X-Country': country,
            },
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onError: (error, handler) {
          if (error.response?.statusCode == 401) inviteAccess.refused(inviteKey);
          handler.next(error);
        },
      ),
    );
  }

  final String _userId;
  final String? _country;
  final Dio _dio;

  String get userId => _userId;

  /// The name on the invite. Fails when the server does not accept it.
  Future<String> inviteName() async {
    final res = await _dio.get<Map<String, dynamic>>('/me');
    return res.data?['name'] as String? ?? '';
  }

  Future<EbayStatus> ebayStatus() async {
    final res = await _dio.get<Map<String, dynamic>>('/health');
    final ebay = res.data?['ebay'] as Map<String, dynamic>? ?? const {};
    return EbayStatus.fromJson(ebay);
  }

  Future<List<CountryOption>> listCountries() async {
    final res = await _dio.get<List<dynamic>>('/stores/countries');
    return (res.data ?? const [])
        .map((e) => CountryOption.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<void> saveCountry(String country) async {
    await _dio.put('/settings', data: {'country': country});
  }

  Future<List<Store>> listStores() async {
    final res = await _dio.get<List<dynamic>>(
      '/stores',
      queryParameters: {
        if (_country != null && _country.isNotEmpty) 'country': _country,
      },
    );
    return (res.data ?? const [])
        .map((e) => Store.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Store>> monitorStores(List<String> storeIds) async {
    final res = await _dio.put<List<dynamic>>(
      '/stores/monitor',
      data: {'storeIds': storeIds},
    );
    return (res.data ?? const [])
        .map((e) => Store.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<Watcher>> listWatchers() async {
    final res = await _dio.get<List<dynamic>>('/watchers');
    return (res.data ?? const [])
        .map((e) => Watcher.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<Watcher> createWatcher(WatcherDraft draft) async {
    final res = await _dio.post<Map<String, dynamic>>('/watchers', data: draft.toJson());
    return Watcher.fromJson(res.data!);
  }

  Future<Watcher> updateWatcher(String id, WatcherDraft draft) async {
    final res = await _dio.patch<Map<String, dynamic>>(
      '/watchers/$id',
      data: draft.toJson(),
    );
    return Watcher.fromJson(res.data!);
  }

  Future<void> deleteWatcher(String id) async {
    await _dio.delete('/watchers/$id');
  }

  Future<ScanResult> scanWatcher(String id) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/watchers/$id/scan',
      options: Options(
        receiveTimeout: const Duration(minutes: 2),
        sendTimeout: const Duration(minutes: 2),
      ),
    );
    return ScanResult.fromJson(res.data!);
  }

  Future<Map<String, dynamic>> scanAll() async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/watchers/scan-all',
      options: Options(
        receiveTimeout: const Duration(minutes: 5),
        sendTimeout: const Duration(minutes: 5),
      ),
    );
    return res.data ?? const {};
  }

  Future<List<Deal>> listDeals({String? watcherId}) async {
    final res = await _dio.get<List<dynamic>>(
      '/deals',
      queryParameters: {
        if (watcherId != null) 'watcherId': watcherId,
      },
    );
    return (res.data ?? const [])
        .map((e) => Deal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// The retailer's own page for a Google Shopping deal, when it can be found.
  Future<String> storeLink(String dealId) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/deals/$dealId/store-link',
      options: Options(receiveTimeout: const Duration(seconds: 50)),
    );
    return res.data!['url'] as String;
  }

  Future<List<AppAlert>> listNotifications() async {
    final res = await _dio.get<List<dynamic>>('/notifications');
    return (res.data ?? const [])
        .map((e) => AppAlert.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AppAlert> markRead(String id) async {
    final res = await _dio.post<Map<String, dynamic>>('/notifications/$id/read');
    return AppAlert.fromJson(res.data!);
  }
}
