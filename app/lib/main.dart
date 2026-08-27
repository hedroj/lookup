import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'navigation/app_router.dart';
import 'services/notification_service.dart';
import 'theme/app_theme.dart';
import 'widgets/in_app_banner.dart';
import 'widgets/scan_scheduler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const ProviderScope(child: LookupApp()));
}

class LookupApp extends StatelessWidget {
  const LookupApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ScanScheduler(
      child: MaterialApp.router(
        title: 'Lookup',
        debugShowCheckedModeBanner: false,
        theme: buildLookupTheme(),
        routerConfig: appRouter,
        builder: (context, child) => InAppBannerHost(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}
