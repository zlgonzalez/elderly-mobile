import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/core/config/app_config.dart';
import 'package:elderly_mobile/core/router/app_router.dart';
import 'package:elderly_mobile/presentation/auth/login_screen.dart';
import 'package:elderly_mobile/presentation/auth/demo_login_screen.dart';

void main() {
  group('Release Surface Lockdown (FR-004, FR-005)', () {
    testWidgets('Root / renders LoginScreen and hides ServerSettings & DemoLogin when allowDevTools is false',
        (tester) async {
      final lockedConfig = AppConfig.fromEnvironment().copyWith(
        allowDevTools: false,
        useMockData: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(
              (ref) => AppConfigNotifier(lockedConfig),
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              final router = ref.watch(routerProvider);
              return MaterialApp.router(routerConfig: router);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(DemoLoginScreen), findsNothing);
      expect(find.byKey(const Key('login_settings_button')), findsNothing);
      expect(find.byKey(const Key('login_demo_selector_button')), findsNothing);
    });

    testWidgets('Direct navigation to /demo-login redirects to / LoginScreen when allowDevTools is false',
        (tester) async {
      final lockedConfig = AppConfig.fromEnvironment().copyWith(
        allowDevTools: false,
        useMockData: false,
      );
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith(
              (ref) => AppConfigNotifier(lockedConfig),
            ),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              final router = ref.watch(routerProvider);
              return MaterialApp.router(routerConfig: router);
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      container.read(routerProvider).go('/demo-login');
      await tester.pumpAndSettle();

      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(DemoLoginScreen), findsNothing);
    });
  });
}
