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
  Future<ScanResult> scan(String id) async {
    opened.add(id);
    return ScanResult(watcherId: id, dealsFound: 0, notificationsCreated: 0, deals: const []);
  }
}

class _FakeDeals extends DealsController {
  @override
  Future<List<Deal>> build() async => const [];
}

class _FakeAlerts extends AlertsController {
  @override
  Future<List<AppAlert>> build() async => const [];
}

class _FakeCountry extends CountryController {
  @override
  Future<String> build() async => 'CA';
}

Future<void> _open(WidgetTester tester, _FakeWatchers watchers) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        countryProvider.overrideWith(_FakeCountry.new),
        watchersProvider.overrideWith(() => watchers),
        dealsProvider.overrideWith(_FakeDeals.new),
        alertsProvider.overrideWith(_FakeAlerts.new),
      ],
      child: MaterialApp(
        home: ScanScheduler(
          child: Consumer(
            builder: (context, ref, child) {
              ref.watch(watchersProvider);
              return const SizedBox();
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rescans every two hours', (tester) async {
    final watchers = _FakeWatchers({'recent': Duration.zero});
    await _open(tester, watchers);

    await tester.pump(const Duration(minutes: 119));
    expect(watchers.scans, 0);
    await tester.pump(const Duration(minutes: 1));
    expect(watchers.scans, 1);
    await tester.pump(const Duration(hours: 2));
    expect(watchers.scans, 2);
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
