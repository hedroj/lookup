import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../utils/startup_scan.dart';
import '../utils/user_errors.dart';

/// How often the open app asks the server for new results.
const checkEvery = Duration(minutes: 5);

/// Catches up on opening, then shows what the server's own scans find.
class ScanScheduler extends ConsumerStatefulWidget {
  const ScanScheduler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScanScheduler> createState() => _ScanSchedulerState();
}

class _ScanSchedulerState extends ConsumerState<ScanScheduler> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  bool _startupStarted = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(checkEvery, (_) => _check());
    _lifecycle = AppLifecycleListener(onResume: _check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _runStartupScans());
  }

  Future<void> _runStartupScans() async {
    if (_startupStarted) return;
    _startupStarted = true;

    try {
      await ref.read(countryProvider.future);
      final watchers = await ref.read(watchersProvider.future);
      final due = watchersDueForScan(watchers, DateTime.now());
      if (due.isEmpty) return;
      final before = await ref.read(alertsProvider.future);

      for (final watcher in due) {
        if (!mounted) return;
        // It may have been turned off or deleted while earlier ones were scanning.
        final current = ref.read(watchersProvider).valueOrNull ?? const [];
        if (!current.any((w) => w.id == watcher.id && w.active)) continue;
        try {
          await ref.read(watchersProvider.notifier).scan(watcher.id);
        } catch (e, st) {
          logAppError('startup-scan:${watcher.id}', e, st);
        }
      }
      if (!mounted) return;
      await announceBestDeals(ref, before);
    } catch (e, st) {
      logAppError('startup-scan', e, st);
    }
  }

  Future<void> _check() async {
    final before = ref.read(alertsProvider).valueOrNull;
    try {
      await ref.read(watchersProvider.notifier).poll();
      if (!mounted) return;
      await ref.read(dealsProvider.notifier).poll();
      if (!mounted) return;
      await ref.read(alertsProvider.notifier).poll();
      // Without an earlier list there is no telling which alerts are new.
      if (!mounted || before == null) return;
      await showNewAlert(ref, before);
    } catch (e, st) {
      logAppError('check-for-results', e, st);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
