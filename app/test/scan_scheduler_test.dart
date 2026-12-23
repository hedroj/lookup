import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/notification.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/providers/app_providers.dart';
import 'package:lookup_app/widgets/scan_scheduler.dart';

class _FakeWatchers extends WatchersController {
  _FakeWatchers(this.lastScans);

  final Map<String, Duration> lastScans;
  final opened = <String>[];
  int scans = 0;
  int polls = 0;

  @override
  Future<List<Watcher>> build() async => [
        for (final entry in lastScans.entries)
          Watcher(
            id: entry.key,
            lastScannedAt: DateTime.now().subtract(entry.value),
            query: 'AirPods',
            matchMode: 'anyKeyword',
            maxPrice: 150,
            minDiscountPercent: 15,
            storeIds: const ['ebay'],
            active: true,
            createdAt: DateTime.utc(2026),
            dealCount: 0,
          ),
      ];

  @override
  Future<void> scanAll() async => scans++;

  @override
  Future<void> poll() async => polls++;

  @override
  Future<ScanResult> scan(String id) async {
    opened.add(id);
    return ScanResult(watcherId: id, dealsFound: 0, notificationsCreated: 0, deals: const []);
  }
}

class _FakeDeals extends DealsController {
  int polls = 0;

  @override
  Future<List<Deal>> build() async => const [];

  @override
  Future<void> poll() async => polls++;
}

AppAlert _alert(String id) => AppAlert(
      id: id,
      watcherId: 'w1',
      dealId: 'd1',
      title: 'New deal: $id',
      body: '',
      read: false,
      createdAt: DateTime.utc(2026),
    );

class _FakeAlerts extends AlertsController {
  List<AppAlert> onServer = [_alert('old')];
  bool offline = false;

  @override
  Future<List<AppAlert>> build() async => onServer;

  @override
  Future<void> poll() async {
    if (offline) throw Exception('offline');
    state = AsyncData(onServer);
  }
}

class _FakeCountry extends CountryController {
  @override
  Future<String> build() async => 'CA';
}

Future<ProviderContainer> _open(
  WidgetTester tester,
  _FakeWatchers watchers, {
  _FakeDeals? deals,
  _FakeAlerts? alerts,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        countryProvider.overrideWith(_FakeCountry.new),
        watchersProvider.overrideWith(() => watchers),
        dealsProvider.overrideWith(() => deals ?? _FakeDeals()),
        alertsProvider.overrideWith(() => alerts ?? _FakeAlerts()),
      ],
      child: MaterialApp(
        home: ScanScheduler(
          child: Consumer(
            builder: (context, ref, child) {
              ref.watch(watchersProvider);
              ref.watch(alertsProvider);
              return const SizedBox();
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(SizedBox).first));
}

void main() {
  testWidgets('checks for new results every five minutes without scanning', (tester) async {
    final watchers = _FakeWatchers({'recent': Duration.zero});
    final deals = _FakeDeals();
    final alerts = _FakeAlerts();
    final container = await _open(tester, watchers, deals: deals, alerts: alerts);

    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect((watchers.polls, deals.polls), (1, 1));
    expect(container.read(inAppBannerProvider), isNull);

    alerts.onServer = [_alert('fresh'), _alert('old')];
    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(container.read(inAppBannerProvider)?.id, 'fresh');
    expect((watchers.scans, watchers.opened.length), (0, 0));
  });

  testWidgets('returning to the app checks at once', (tester) async {
    final watchers = _FakeWatchers({'recent': Duration.zero});
    await _open(tester, watchers);

    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pump();
    expect(watchers.polls, 1);
  });

  testWidgets('a failed check keeps what is shown', (tester) async {
    final alerts = _FakeAlerts()..offline = true;
    final container = await _open(tester, _FakeWatchers({'recent': Duration.zero}), alerts: alerts);

    await tester.pump(const Duration(minutes: 5));
    await tester.pump();
    expect(container.read(alertsProvider).valueOrNull?.single.id, 'old');
    expect(container.read(alertsProvider).hasError, isFalse);
  });

  testWidgets('opening the app rescans only watchers with old results', (tester) async {
    final watchers = _FakeWatchers({
      'recent': const Duration(minutes: 30),
      'old': const Duration(hours: 3),
    });
    await _open(tester, watchers);

    expect(watchers.opened, ['old']);
    expect(watchers.scans, 0);
  });
}
