import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/app_providers.dart';

class ScanScheduler extends ConsumerStatefulWidget {
  const ScanScheduler({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ScanScheduler> createState() => _ScanSchedulerState();
}

class _ScanSchedulerState extends ConsumerState<ScanScheduler> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => _tick());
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
