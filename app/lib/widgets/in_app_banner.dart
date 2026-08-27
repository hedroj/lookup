import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../models/notification.dart';
import '../providers/app_providers.dart';
import '../theme/app_theme.dart';

class InAppBannerHost extends ConsumerWidget {
  const InAppBannerHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banner = ref.watch(inAppBannerProvider);
    return Stack(
      children: [
        child,
        if (banner != null)
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.paddingOf(context).top + 8,
            child: _Banner(alert: banner),
          ),
      ],
    );
  }
}

class _Banner extends ConsumerWidget {
  const _Banner({required this.alert});

  final AppAlert alert;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          ref.read(inAppBannerProvider.notifier).state = null;
          context.push('/deals/${alert.dealId}');
        },
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: lookupCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: lookupLime),
            boxShadow: const [
              BoxShadow(color: Color(0x1A111827), blurRadius: 18, offset: Offset(0, 8)),
            ],
          ),
          child: Row(
            children: [
              const Icon(Icons.local_offer_rounded, color: lookupLime),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      alert.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: lookupMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => ref.read(inAppBannerProvider.notifier).state = null,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
