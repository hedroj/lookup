import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/notification.dart';
import 'package:lookup_app/models/store.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/providers/app_providers.dart';
import 'package:lookup_app/screens/home_screen.dart';
import 'package:lookup_app/screens/watcher_editor_screen.dart';
import 'package:lookup_app/theme/app_theme.dart';

Watcher _watcher({required bool active}) => Watcher(
      id: 'w1',
      query: 'AirPods',
      matchMode: 'anyKeyword',
      maxPrice: 150,
      minDiscountPercent: 15,
      storeIds: const ['ebay'],
      active: active,
      createdAt: DateTime.utc(2026),
      dealCount: 0,
    );

class _FakeWatchers extends WatchersController {
  _FakeWatchers(this.initial, {this.failSave = false});

  final Watcher initial;
  final bool failSave;
  final saved = <WatcherDraft>[];
  final scanned = <String>[];

  @override
  Future<List<Watcher>> build() async => [initial];

  @override
  Future<void> save(String id, WatcherDraft draft) async {
    saved.add(draft);
    state = AsyncData([initial.copyWith(active: draft.active)]);
    if (failSave) throw Exception('offline');
  }

  @override
  Future<ScanResult> scan(String id) async {
    scanned.add(id);
    throw Exception('no server in tests');
  }
}

class _FakeCatalog extends CatalogController {
  @override
  Future<List<Store>> build() async => const [];
}

class _FakeDeals extends DealsController {
  @override
  Future<List<Deal>> build() async => const [];
}

class _FakeAlerts extends AlertsController {
  @override
  Future<List<AppAlert>> build() async => const [];
}

Future<void> _pump(WidgetTester tester, _FakeWatchers watchers, Widget screen) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        watchersProvider.overrideWith(() => watchers),
        catalogProvider.overrideWith(_FakeCatalog.new),
        dealsProvider.overrideWith(_FakeDeals.new),
        alertsProvider.overrideWith(_FakeAlerts.new),
        ebayStatusProvider.overrideWith((ref) => throw Exception('no server in tests')),
      ],
      child: MaterialApp(theme: buildLookupTheme(), home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('turning a watcher off keeps its settings and does not scan', (tester) async {
    final watchers = _FakeWatchers(_watcher(active: true));
    await _pump(tester, watchers, const HomeScreen());

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    final draft = watchers.saved.single;
    expect(draft.active, isFalse);
    expect(draft.query, 'AirPods');
    expect(draft.matchMode, 'anyKeyword');
    expect(draft.maxPrice, 150);
    expect(draft.minDiscountPercent, 15);
    expect(draft.storeIds, ['ebay']);
    expect(watchers.scanned, isEmpty);
    expect(find.text('Inactive'), findsOneWidget);
    expect(find.byTooltip('Activate to scan'), findsOneWidget);
  });

  testWidgets('turning a watcher on scans it right away', (tester) async {
    final watchers = _FakeWatchers(_watcher(active: false));
    await _pump(tester, watchers, const HomeScreen());

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(watchers.saved.single.active, isTrue);
    expect(watchers.scanned, ['w1']);
    expect(find.text('Active'), findsOneWidget);
  });

  testWidgets('a failed change puts the switch back', (tester) async {
    final watchers = _FakeWatchers(_watcher(active: true), failSave: true);
    await _pump(tester, watchers, const HomeScreen());

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(find.text('Active'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('the editor opens an inactive watcher as inactive', (tester) async {
    final watchers = _FakeWatchers(_watcher(active: false));
    await _pump(tester, watchers, const WatcherEditorScreen(watcherId: 'w1'));

    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text('Save'), findsOneWidget);
  });
}
