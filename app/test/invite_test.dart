import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lookup_app/providers/app_providers.dart';
import 'package:lookup_app/screens/invite_screen.dart';
import 'package:lookup_app/services/invite_access.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _first = 'first-key-1234567890abcdef';
const _second = 'second_key-1234567890abcdef';

Future<String> _server(String key) async {
  if (key == _first) return 'Sam';
  if (key == _second) return 'Kim';
  final request = RequestOptions(path: '/me');
  throw DioException(
    requestOptions: request,
    type: DioExceptionType.badResponse,
    response: Response(requestOptions: request, statusCode: 401),
  );
}

Future<GoRouter> _pump(WidgetTester tester, String location, {String? saved}) async {
  SharedPreferences.setMockInitialValues({if (saved != null) 'lookup_invite_key': saved});
  inviteAccess.accept('');
  inviteAccess.load(saved);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => Consumer(
          builder: (_, ref, __) =>
              Text('home ${ref.watch(identityProvider).valueOrNull?.inviteKey}'),
        ),
      ),
      GoRoute(path: '/invite', builder: (_, __) => const InviteScreen()),
      GoRoute(
        path: '/invite/:key',
        builder: (_, state) => InviteScreen(linkKey: state.pathParameters['key']),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [inviteNameProvider.overrideWithValue(_server)],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

Future<String?> _savedKey() async =>
    (await SharedPreferences.getInstance()).getString('lookup_invite_key');

void main() {
  test('finds the key in a link or on its own', () {
    expect(inviteKeyFrom(' https://lookup.example/#/invite/$_first\n'), _first);
    expect(inviteKeyFrom(_second), _second);
    expect(inviteKeyFrom('https://lookup.example/'), isNull);
    expect(inviteKeyFrom(''), isNull);
  });

  test('only a refusal of the current key asks for an invite', () {
    final access = InviteAccess()..load('old');
    access.accept('new');
    access.refused('old');
    expect(access.denied, isFalse);
    access.refused('new');
    expect(access.denied, isTrue);
    access.accept('newer');
    expect(access.denied, isFalse);
  });

  testWidgets('a link is saved and opens the app', (tester) async {
    final router = await _pump(tester, '/invite/$_first');
    expect(find.text('home $_first'), findsOneWidget);
    expect(router.routerDelegate.currentConfiguration.uri.path, '/');
    expect(await _savedKey(), _first);
  });

  testWidgets('a bad link is refused and a pasted one works', (tester) async {
    await _pump(tester, '/invite');
    await tester.tap(find.text('Open Lookup'));
    await tester.pumpAndSettle();
    expect(find.text('Paste the whole invite link you were sent.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'revoked-key-1234567890abcdef');
    await tester.tap(find.text('Open Lookup'));
    await tester.pumpAndSettle();
    expect(find.text('This invite link no longer works. Ask for a new one.'), findsOneWidget);
    expect(await _savedKey(), isNull);

    await tester.enterText(find.byType(TextField), 'https://lookup.example/#/invite/$_second');
    await tester.tap(find.text('Open Lookup'));
    await tester.pumpAndSettle();
    expect(find.text('home $_second'), findsOneWidget);
  });

  testWidgets('another invite is used only after asking', (tester) async {
    final router = await _pump(tester, '/invite/$_second', saved: _first);
    expect(find.text('Switch to Kim?'), findsOneWidget);
    await tester.tap(find.text('Keep the current one'));
    await tester.pumpAndSettle();
    expect(find.text('home $_first'), findsOneWidget);

    router.go('/invite/$_second');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    expect(find.text('home $_second'), findsOneWidget);
    expect(await _savedKey(), _second);
  });
}
