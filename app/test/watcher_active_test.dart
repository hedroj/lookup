import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lookup_app/models/deal.dart';
import 'package:lookup_app/models/notification.dart';
import 'package:lookup_app/models/store.dart';
import 'package:lookup_app/models/watcher.dart';
import 'package:lookup_app/navigation/app_router.dart';
import 'package:lookup_app/providers/app_providers.dart';
import 'package:lookup_app/theme/app_theme.dart';

Watcher _watcher(String id, String query, {bool active = true}) => Watcher(
      id: id,
      query: query,
      matchMode: 'anyKeyword',
      maxPrice: 150,
      minDiscountPercent: 15,
      storeIds: const ['ebay'],
      active: active,
      createdAt: DateTime.utc(2026),
      dealCount: 0,
    );

class _FakeWatchers extends WatchersController {
  _FakeWatchers(this.watchers, {this.failSave = false});

  List<Watcher> watchers;
  final bool failSave;
  final saved = <WatcherDraft>[];
  final scanned = <String>[];

  @override
  Future<List<Watcher>> build() async => watchers;

  @override
  Future<void> save(String id, WatcherDraft draft) async {
    if (failSave) throw Exception('offline');
    saved.add(draft);
    watchers = [
      for (final w in watchers) w.id == id ? w.copyWith(active: draft.active) : w,
    ];
    state = AsyncData(watchers);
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

Future<void> _pump(WidgetTester tester, _FakeWatchers watchers, String location) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        watchersProvider.overrideWith(() => watchers),
        catalogProvider.overrideWith(_FakeCatalog.new),
        dealsProvider.overrideWith(_FakeDeals.new),
        alertsProvider.overrideWith(_FakeAlerts.new),
        ebayStatusProvider.overrideWith((ref) => throw Exception('no server in tests')),
      ],
      child: MaterialApp.router(theme: buildLookupTheme(), routerConfig: appRouter),
    ),
  );
  appRouter.go(location);
  await tester.pumpAndSettle();
}

void main() {
  _FakeWatchers both({bool failSave = false}) => _FakeWatchers(
        [_watcher('w1', 'AirPods'), _watcher('w2', 'Desk lamp', active: false)],
        failSave: failSave,
      );

  testWidgets('home shows only active watchers and no switch', (tester) async {
    await _pump(tester, both(), '/');

    expect(find.text('AirPods'), findsOneWidget);
    expect(find.text('Desk lamp'), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('home explains when every watcher is inactive', (tester) async {
    await _pump(tester, _FakeWatchers([_watcher('w1', 'AirPods', active: false)]), '/');

    expect(find.textContaining('All your watchers are inactive'), findsOneWidget);
    expect(find.text('Create your first watcher'), findsNothing);
  });

  testWidgets('the Watchers tab lists all and filters by state', (tester) async {
    await _pump(tester, both(), '/');
    await tester.tap(find.widgetWithText(NavigationDestination, 'Watchers'));
    await tester.pumpAndSettle();
    expect(find.text('AirPods'), findsOneWidget);
    expect(find.text('Desk lamp'), findsOneWidget);

    await tester.tap(find.text('Active (1)'));
    await tester.pumpAndSettle();
    expect(find.text('AirPods'), findsOneWidget);
    expect(find.text('Desk lamp'), findsNothing);

    await tester.tap(find.text('Inactive (1)'));
    await tester.pumpAndSettle();
    expect(find.text('AirPods'), findsNothing);
    expect(find.text('Desk lamp'), findsOneWidget);
  });

  testWidgets('a row switch deactivates only its watcher', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers');
    await tester.tap(find.byTooltip('Deactivate watcher'));
    await tester.pumpAndSettle();

    expect(watchers.saved.single.query, 'AirPods');
    expect(watchers.saved.single.active, isFalse);
    expect(watchers.scanned, isEmpty);
    expect(find.text('Inactive (2)'), findsOneWidget);
    expect(find.text('Edit watcher'), findsNothing);
  });

  testWidgets('a row switch activates and scans', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers');
    await tester.tap(find.byTooltip('Activate watcher'));
    await tester.pumpAndSettle();

    expect(watchers.saved.single.query, 'Desk lamp');
    expect(watchers.scanned, ['w2']);
    expect(find.text('Active (2)'), findsOneWidget);
  });

  testWidgets('a failed row change leaves the switch as it was', (tester) async {
    await _pump(tester, both(failSave: true), '/watchers');
    await tester.tap(find.byTooltip('Deactivate watcher'));
    await tester.pumpAndSettle();

    expect(find.text('Active (1)'), findsOneWidget);
    expect(find.byType(SnackBar), findsWidgets);
    final row = find.byTooltip('Deactivate watcher');
    final control = find.descendant(of: row, matching: find.byType(Switch));
    expect(tester.widget<Switch>(control).onChanged, isNotNull);
  });

  testWidgets('deactivating saves at once, keeps settings and does not scan', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers/w1/edit');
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

    // Saving other changes afterwards must not turn it back on.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(watchers.saved.last.active, isFalse);
    expect(watchers.scanned, isEmpty);
    expect(find.text('Inactive (2)'), findsOneWidget);
  });

  testWidgets('a deal can need the price or the discount', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers/w2/edit');
    await tester.scrollUntilVisible(
      find.text('Only deals that are \$150 or less and at least 15% off.'),
      100,
      scrollable: find.byType(Scrollable).first,
    );

    await tester.tap(find.text('Price or discount'));
    await tester.pumpAndSettle();
    expect(find.text('Deals that are \$150 or less, or at least 15% off at any price.'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(watchers.saved.single.matchEither, isTrue);
    expect(watchers.saved.single.toJson()['matchEither'], isTrue);
  });

  testWidgets('min price and excluded words are saved', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers/w2/edit');
    Finder field(String hint) => find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == hint,
        );

    await tester.enterText(field('No minimum'), '200');
    await tester.pumpAndSettle();
    expect(find.text('Higher than the max price'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(watchers.saved, isEmpty);

    await tester.enterText(field('No minimum'), '49.99');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      field('manual, part, knob'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(field('manual, part, knob'), 'manual, , print ad ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final json = watchers.saved.single.toJson();
    expect(json['minPrice'], 49.99);
    expect(json['excludeWords'], ['manual', 'print ad']);
  });

  test('min price and excluded words are kept and shown', () {
    final watcher = _watcher('w1', 'AirPods')
        .copyWith(minPrice: 49.99, excludeWords: ['case', 'tips'], matchEither: true);
    expect(
      watcher.criteriaLabel,
      'Any keyword · Min \$49.99 · Max \$150 or min 15% off · Not: case, tips',
    );
    final draft = WatcherDraft.fromWatcher(watcher.copyWith(active: false));
    expect((draft.minPrice, draft.excludeWords.length), (49.99, 2));
    expect(watcher.copyWith(clearMinPrice: true).minPrice, isNull);
  });

  test('criteria labels say "or" only when both limits are set', () {
    final watcher = _watcher('w1', 'AirPods').copyWith(matchEither: true);
    expect(watcher.criteriaLabel, 'Any keyword · Max \$150 or min 15% off');
    expect(watcher.copyWith(matchEither: false).criteriaLabel, 'Any keyword · Max \$150 · Min 15% off');
    expect(watcher.copyWith(clearMaxPrice: true).criteriaLabel, 'Any keyword · Min 15% off');
    expect(watcher.copyWith(minDiscountPercent: 0).criteriaLabel, 'Any keyword · Max \$150 · Min 0% off');
    expect(WatcherDraft.fromWatcher(watcher).matchEither, isTrue);
  });

  testWidgets('activating saves and scans at once', (tester) async {
    final watchers = both();
    await _pump(tester, watchers, '/watchers/w2/edit');
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(watchers.saved.single.active, isTrue);
    expect(watchers.scanned, ['w2']);
    // The scan failed here, but the watcher was saved and stays on.
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('a failed change puts the switch back', (tester) async {
    await _pump(tester, both(failSave: true), '/watchers/w1/edit');
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.byType(SnackBar), findsWidgets);
  });

  testWidgets('a failed save stays in the editor with a message', (tester) async {
    await _pump(tester, both(failSave: true), '/watchers/w1/edit');
    await tester.tap(find.text('Save and scan'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsWidgets);
    expect(find.text('Edit watcher'), findsOneWidget);
  });
}
