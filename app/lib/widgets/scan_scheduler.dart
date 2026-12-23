import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';
import '../utils/startup_scan.dart';
import '../utils/user_errors.dart';

class ScanScheduler extends ConsumerStatefulWidget {
  const ScanScheduler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScanScheduler> createState() => _ScanSchedulerState();
}

class _ScanSchedulerState extends ConsumerState<ScanScheduler> {
  Timer? _timer;
  bool _startupStarted = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(rescanEvery, (_) => _tick());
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

  Future<void> _tick() async {
    final watchers = ref.read(watchersProvider).valueOrNull ?? const [];
    if (watchers.where((w) => w.active).isEmpty) return;
    final before = ref.read(alertsProvider).valueOrNull ?? const [];
    await ref.read(watchersProvider.notifier).scanAll();
    if (!mounted) return;
    await announceBestDeals(ref, before);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
