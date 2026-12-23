import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../api/api_client.dart';
import '../models/deal.dart';
import '../models/notification.dart';
import '../models/store.dart';
import '../models/watcher.dart';
import '../services/detect_country.dart';
import '../services/invite_access.dart';
import '../services/notification_service.dart';

const _webDebugUserId = 'lookup-local-web';
const _inviteKeyPrefKey = 'lookup_invite_key';
const _countryPrefKey = 'lookup_country';
const _countrySourcePrefKey = 'lookup_country_source';
const _countrySourceUser = 'user';
const _countrySourceAuto = 'auto';

typedef Identity = ({String userId, String? inviteKey});

/// The invite signs a person in. The user id is only for a server with invites off.
final identityProvider = FutureProvider<Identity>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  final inviteKey = prefs.getString(_inviteKeyPrefKey);
  inviteAccess.load(inviteKey);
  return (userId: await _localUserId(prefs), inviteKey: inviteKey);
});

/// Saves an invite the server has accepted, then reloads everything as that person.
Future<void> acceptInvite(WidgetRef ref, String key) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_inviteKeyPrefKey, key);
  inviteAccess.accept(key);
  ref.invalidate(identityProvider);
}

Future<String> _localUserId(SharedPreferences prefs) async {
  const fromEnv = String.fromEnvironment('LOOKUP_USER_ID');
  if (fromEnv.isNotEmpty) return fromEnv;

  var id = prefs.getString('lookup_user_id');
  if (id == null || id.isEmpty) {
    // `flutter run -d chrome` launches a throwaway Chrome profile, so
    // SharedPreferences is empty on every full restart. Reuse one local
    // web identity so watchers on the API survive.
    id = (kIsWeb && kDebugMode) ? _webDebugUserId : const Uuid().v4();
    await prefs.setString('lookup_user_id', id);
  }
  return id;
}

class CountryController extends AsyncNotifier<String> {
  @override
  Future<String> build() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_countryPrefKey);
    final source = prefs.getString(_countrySourcePrefKey);
    final locale = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
    final detected = detectShopperCountry(localeCountry: locale);

    // Keep an explicit Discover-stores choice. Replace the old locale guess
    // (en-US on a Canadian PC) with the time-zone country.
    final chosen = source == _countrySourceUser && saved != null && saved.isNotEmpty;
    final code = chosen ? saved.toUpperCase() : detected;
    final identity = await ref.watch(identityProvider.future);
    await _persist(
      code,
      chosen ? _countrySourceUser : _countrySourceAuto,
      identity,
    );
    return code;
  }

  Future<void> setCountry(String code) async {
    final next = code.toUpperCase();
    final identity = await ref.read(identityProvider.future);
    await _persist(next, _countrySourceUser, identity);
    state = AsyncData(next);
    ref.invalidate(catalogProvider);
    ref.invalidate(dealsProvider);
  }

  Future<void> _persist(String code, String source, Identity identity) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_countryPrefKey, code);
    await prefs.setString(_countrySourcePrefKey, source);
    try {
      await _apiFor(identity, code).saveCountry(code);
    } catch (_) {}
  }
}

final countryProvider = AsyncNotifierProvider<CountryController, String>(CountryController.new);

final countriesProvider = FutureProvider<List<CountryOption>>((ref) async {
  final api = await lookupApi(ref);
  return api.listCountries();
});

Future<LookupApi> lookupApi(Ref ref) async {
  final identity = await ref.watch(identityProvider.future);
  final country = await ref.watch(countryProvider.future);
  return _apiFor(identity, country);
}

LookupApi _apiFor(Identity identity, String? country) =>
    LookupApi(userId: identity.userId, inviteKey: identity.inviteKey, country: country);

final apiProvider = Provider<LookupApi?>((ref) {
  final identity = ref.watch(identityProvider).valueOrNull;
  final country = ref.watch(countryProvider).valueOrNull;
  if (identity == null) return null;
  return _apiFor(identity, country);
});

class CatalogController extends AsyncNotifier<List<Store>> {
  @override
  Future<List<Store>> build() async {
    final api = await _api();
    return api.listStores();
  }

  Future<LookupApi> _api() => lookupApi(ref);

  Future<void> saveMonitored(Set<String> ids) async {
    final current = state.valueOrNull ?? const <Store>[];
    if (current.isNotEmpty) {
      state = AsyncData([
        for (final store in current) store.copyWith(monitored: ids.contains(store.id)),
      ]);
    }
    final api = await _api();
    state = await AsyncValue.guard(() => api.monitorStores(ids.toList()));
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final api = await _api();
      return api.listStores();
    });
  }
}

final catalogProvider = AsyncNotifierProvider<CatalogController, List<Store>>(
  CatalogController.new,
);

class WatchersController extends AsyncNotifier<List<Watcher>> {
  @override
  Future<List<Watcher>> build() async {
    final api = await lookupApi(ref);
    return api.listWatchers();
  }

  Future<LookupApi> _api() => lookupApi(ref);

  Future<Watcher> create(WatcherDraft draft) async {
    final api = await _api();
    final created = await api.createWatcher(draft);
    await refresh();
    return created;
  }

  Future<void> save(String id, WatcherDraft draft) async {
    final previous = state;
    final current = state.valueOrNull;
    if (current != null) {
      state = AsyncData([
        for (final watcher in current)
          if (watcher.id == id)
            watcher.copyWith(
              query: draft.query,
              matchMode: draft.matchMode,
              maxPrice: draft.maxPrice,
              clearMaxPrice: draft.maxPrice == null,
              minDiscountPercent: draft.minDiscountPercent,
              matchEither: draft.matchEither,
              minPrice: draft.minPrice,
              clearMinPrice: draft.minPrice == null,
              excludeWords: draft.excludeWords,
              storeIds: draft.storeIds,
              active: draft.active,
            )
          else
            watcher,
      ]);
    }
    try {
      final api = await _api();
      await api.updateWatcher(id, draft);
    } catch (_) {
      state = previous;
      rethrow;
    }
    await refresh();
  }

  Future<void> setMinDiscount(String id, double minOff) async {
    final watcher = _byId(id);
    if (watcher == null) return;
    await save(id, WatcherDraft.fromWatcher(watcher.copyWith(minDiscountPercent: minOff)));
  }

  Future<void> setActive(String id, bool active) async {
    final watcher = _byId(id);
    if (watcher == null || watcher.active == active) return;
    await save(id, WatcherDraft.fromWatcher(watcher.copyWith(active: active)));
  }

  Watcher? _byId(String id) {
    for (final watcher in state.valueOrNull ?? const <Watcher>[]) {
      if (watcher.id == id) return watcher;
    }
    return null;
  }

  Future<void> remove(String id) async {
    final api = await _api();
    await api.deleteWatcher(id);
    await refresh();
  }

  Future<ScanResult> scan(String id) async {
    _setWatcherScanning(ref, id, true);
    try {
      final api = await _api();
      final result = await api.scanWatcher(id);
      await refresh();
      await ref.read(dealsProvider.notifier).refresh();
      ref.invalidate(alertsProvider);
      ref.invalidate(ebayStatusProvider);
      return result;
    } finally {
      _setWatcherScanning(ref, id, false);
    }
  }

  /// Shows new results, but keeps the current ones if the server cannot be reached.
  Future<void> poll() async {
    final api = await lookupApi(ref);
    state = AsyncData(await api.listWatchers());
  }

  Future<void> scanAll() async {
    final api = await _api();
    final current = await api.listWatchers();
    final active = current.where((w) => w.active).toList();
    if (active.isEmpty) return;
    state = AsyncData(current);

    _setWatchersScanning(ref, active.map((w) => w.id));
    try {
      for (final watcher in active) {
        // It may have been turned off or deleted while earlier ones were scanning.
        if (_byId(watcher.id)?.active != true) {
          _setWatcherScanning(ref, watcher.id, false);
          continue;
        }
        await api.scanWatcher(watcher.id);
        _setWatcherScanning(ref, watcher.id, false);
        await refresh();
        await ref.read(dealsProvider.notifier).refresh();
      }
      ref.invalidate(alertsProvider);
      ref.invalidate(ebayStatusProvider);
    } catch (e) {
      _setWatchersScanning(ref, const []);
      rethrow;
    }
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final api = await _api();
      return api.listWatchers();
    });
  }
}

final watchersProvider = AsyncNotifierProvider<WatchersController, List<Watcher>>(
  WatchersController.new,
);

class DealsController extends AsyncNotifier<List<Deal>> {
  @override
  Future<List<Deal>> build() async {
    final api = await lookupApi(ref);
    return api.listDeals();
  }

  /// Shows new results, but keeps the current ones if the server cannot be reached.
  Future<void> poll() async {
    final api = await lookupApi(ref);
    state = AsyncData(await api.listDeals());
  }

  Future<void> refresh({bool keepPrevious = true}) async {
    ref.invalidate(ebayStatusProvider);
    if (keepPrevious) {
      state = const AsyncLoading<List<Deal>>().copyWithPrevious(state);
    }
    state = await AsyncValue.guard(() async {
      final api = await lookupApi(ref);
      return api.listDeals();
    });
  }
}

final dealsProvider = AsyncNotifierProvider<DealsController, List<Deal>>(
  DealsController.new,
);

final ebayStatusProvider = FutureProvider<EbayStatus>((ref) async {
  final api = await lookupApi(ref);
  return api.ebayStatus();
});

class AlertsController extends AsyncNotifier<List<AppAlert>> {
  @override
  Future<List<AppAlert>> build() async {
    final api = await lookupApi(ref);
    return api.listNotifications();
  }

  /// Shows new results, but keeps the current ones if the server cannot be reached.
  Future<void> poll() async {
    final api = await lookupApi(ref);
    state = AsyncData(await api.listNotifications());
  }

  Future<void> markRead(String id) async {
    final api = await lookupApi(ref);
    await api.markRead(id);
    await refresh();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(() async {
      final api = await lookupApi(ref);
      return api.listNotifications();
    });
  }
}

final alertsProvider = AsyncNotifierProvider<AlertsController, List<AppAlert>>(
  AlertsController.new,
);

final unreadCountProvider = Provider<int>((ref) {
  return ref.watch(alertsProvider).valueOrNull?.where((a) => !a.read).length ?? 0;
});

final inAppBannerProvider = StateProvider<AppAlert?>((ref) => null);

final scanningWatcherIdsProvider = StateProvider<Set<String>>((ref) => const {});

void _setWatcherScanning(Ref ref, String watcherId, bool scanning) {
  final notifier = ref.read(scanningWatcherIdsProvider.notifier);
  final next = {...notifier.state};
  if (scanning) {
    next.add(watcherId);
  } else {
    next.remove(watcherId);
  }
  notifier.state = next;
}

void _setWatchersScanning(Ref ref, Iterable<String> watcherIds) {
  ref.read(scanningWatcherIdsProvider.notifier).state = watcherIds.toSet();
}

final dealByIdProvider = Provider.family<Deal?, String>((ref, id) {
  final deals = ref.watch(dealsProvider).valueOrNull ?? const [];
  for (final deal in deals) {
    if (deal.id == id) return deal;
  }
  final alerts = ref.watch(alertsProvider).valueOrNull ?? const [];
  for (final alert in alerts) {
    if (alert.deal?.id == id) return alert.deal;
  }
  return null;
});

final watcherByIdProvider = Provider.family<Watcher?, String>((ref, id) {
  final watchers = ref.watch(watchersProvider).valueOrNull ?? const [];
  for (final watcher in watchers) {
    if (watcher.id == id) return watcher;
  }
  return null;
});

Future<void> announceBestDeals(WidgetRef ref, List<AppAlert> before) async {
  await ref.read(alertsProvider.notifier).refresh();
  await showNewAlert(ref, before);
}

/// Shows the latest alert that was not there [before], if any.
Future<void> showNewAlert(WidgetRef ref, List<AppAlert> before) async {
  final after = ref.read(alertsProvider).valueOrNull ?? const [];
  final beforeIds = before.map((a) => a.id).toSet();
  final fresh = after.where((a) => !beforeIds.contains(a.id)).toList();
  if (fresh.isEmpty) return;
  final latest = fresh.first;
  ref.read(inAppBannerProvider.notifier).state = latest;
  await NotificationService.instance.show(latest.title, latest.body);
}
