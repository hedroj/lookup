import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../screens/deal_detail_screen.dart';
import '../screens/deals_screen.dart';
import '../screens/discover_stores_screen.dart';
import '../screens/home_screen.dart';
import '../screens/invite_screen.dart';
import '../screens/notifications_screen.dart';
import '../screens/watcher_deals_screen.dart';
import '../screens/watcher_editor_screen.dart';
import '../screens/watchers_screen.dart';
import '../services/invite_access.dart';
import 'app_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  refreshListenable: inviteAccess,
  redirect: (context, state) =>
      inviteAccess.denied && !state.uri.path.startsWith('/invite') ? '/invite' : null,
  routes: [
    GoRoute(path: '/invite', builder: (context, state) => const InviteScreen()),
    GoRoute(
      path: '/invite/:key',
      builder: (context, state) => InviteScreen(
        key: state.pageKey,
        linkKey: state.pathParameters['key'],
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => AppShell(navigationShell: navigationShell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              pageBuilder: (context, state) => const NoTransitionPage(child: HomeScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/watchers',
              pageBuilder: (context, state) => const NoTransitionPage(child: WatchersScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/deals',
              pageBuilder: (context, state) => const NoTransitionPage(child: DealsScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/alerts',
              pageBuilder: (context, state) => const NoTransitionPage(child: NotificationsScreen()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/stores',
              pageBuilder: (context, state) => const NoTransitionPage(child: DiscoverStoresScreen()),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      parentNavigatorKey: rootNavigatorKey,
      path: '/watchers/new',
      builder: (context, state) => const WatcherEditorScreen(),
    ),
    GoRoute(
      parentNavigatorKey: rootNavigatorKey,
      path: '/watchers/:id/edit',
      builder: (context, state) => WatcherEditorScreen(watcherId: state.pathParameters['id']),
    ),
    GoRoute(
      parentNavigatorKey: rootNavigatorKey,
      path: '/watchers/:id/deals',
      builder: (context, state) => WatcherDealsScreen(
        watcherId: state.pathParameters['id']!,
        storeId: state.uri.queryParameters['store'],
      ),
    ),
    GoRoute(
      parentNavigatorKey: rootNavigatorKey,
      path: '/deals/:id',
      builder: (context, state) => DealDetailScreen(dealId: state.pathParameters['id']!),
    ),
  ],
);
