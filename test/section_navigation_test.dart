import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hid_wiggle/core/widgets/app_shell.dart';

void main() {
  for (final initialLocation in ['/settings', '/settings/detail']) {
    for (final destination in ['Dashboard', 'Modes', 'Scheduler', 'Settings']) {
      testWidgets(
        'bottom $destination leaves stacked subsections from $initialLocation',
        (tester) async {
          final navigatorKey = GlobalKey<NavigatorState>();
          final router = GoRouter(
            initialLocation: initialLocation,
            routes: [
              ShellRoute(
                navigatorKey: navigatorKey,
                builder: (context, state, child) =>
                    AppShell(navigatorKey: navigatorKey, child: child),
                routes: [
                  for (final path in [
                    'dashboard',
                    'modes',
                    'scheduler',
                    'settings',
                  ])
                    GoRoute(
                      path: '/$path',
                      pageBuilder: (context, state) => NoTransitionPage(
                        key: state.pageKey,
                        child: Scaffold(body: Text('$path root')),
                      ),
                      routes: [
                        if (path == 'settings')
                          GoRoute(
                            path: 'detail',
                            builder: (_, _) =>
                                const Scaffold(body: Text('Routed detail')),
                          ),
                      ],
                    ),
                ],
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(MaterialApp.router(routerConfig: router));
          await tester.pumpAndSettle();
          for (final name in ['Settings subsection', 'Nested details']) {
            navigatorKey.currentState!.push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(body: Text(name)),
              ),
            );
            await tester.pumpAndSettle();
          }
          expect(find.text('Nested details'), findsOneWidget);
          await tester.tap(find.text(destination));
          await tester.pumpAndSettle();
          expect(
            find.text('${destination.toLowerCase()} root'),
            findsOneWidget,
          );
          expect(find.text('Nested details'), findsNothing);
          router.go('/settings');
          await tester.pumpAndSettle();
          expect(find.text('settings root'), findsOneWidget);
          expect(find.text('Settings subsection'), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
