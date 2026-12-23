import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../providers/app_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/async_error_view.dart';
import '../utils/user_errors.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    final format = DateFormat.MMMd().add_jm();

    return Scaffold(
      appBar: AppBar(title: const Text('Deal alerts')),
      body: alerts.when(
        loading: () => const Center(child: CircularProgressIndicator(color: lookupLime)),
        error: (e, st) {
          logAppError('alerts', e, st);
          return AsyncErrorView(
            error: e,
            title: "Couldn't load alerts.",
            onRetry: () => ref.read(alertsProvider.notifier).refresh(),
          );
        },
        data: (items) {
          if (items.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'When a scan finds a new deal or a price drop that meets your criteria, it lands here.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: lookupMuted, height: 1.4),
                ),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final alert = items[index];
              return Card(
                color: alert.read ? lookupCard : const Color(0xFFE8D5A3),
                child: ListTile(
                  leading: Icon(
                    alert.read ? Icons.notifications_none : Icons.notifications_active,
                    color: alert.read ? lookupMuted : lookupLime,
                  ),
                  title: Text(
                    alert.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: alert.read ? lookupMuted : lookupCream,
                    ),
                  ),
                  subtitle: Text(
                    '${alert.body}\n${format.format(alert.createdAt.toLocal())}',
                    style: const TextStyle(color: lookupMuted, fontSize: 12, height: 1.35),
                  ),
                  isThreeLine: true,
                  onTap: () async {
                    await ref.read(alertsProvider.notifier).markRead(alert.id);
                    if (context.mounted) context.push('/deals/${alert.dealId}');
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
