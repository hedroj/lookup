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
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _runStartupScans());
  }

  Future<void> _runStartupScans() async {
    if (_startupStarted) return;
    _startupStarted = true;

    try {
      await ref.read(countryProvider.future);
      final watchers = await ref.read(watchersProvider.future);
      final deals = await ref.read(dealsProvider.future);
      final pending = watchersPendingInitialScan(watchers: watchers, deals: deals);
      if (pending.isEmpty) return;

      for (final watcher in pending) {
        if (!mounted) return;
        try {
          await ref.read(watchersProvider.notifier).scan(watcher.id);
        } catch (e, st) {
          logAppError('startup-scan:${watcher.id}', e, st);
        }
      }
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
