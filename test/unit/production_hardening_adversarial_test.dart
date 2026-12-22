import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:elderly_mobile/core/config/app_config.dart';
import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/core/router/app_router.dart';
import 'package:elderly_mobile/core/security/inactivity_timeout_controller.dart';
import 'package:elderly_mobile/core/security/secure_token_storage.dart';
import 'package:elderly_mobile/core/telemetry/privacy/pii_sanitizer.dart';
import 'package:elderly_mobile/core/telemetry/telemetry_service.dart';
import 'package:elderly_mobile/data/repositories/http_auth_repository.dart';
import 'package:elderly_mobile/data/repositories/http_health_vitals_repository.dart';
import 'package:elderly_mobile/data/repositories/http_mood_repository.dart';
import 'package:elderly_mobile/domain/entities/user_profile.dart';
import 'package:elderly_mobile/presentation/auth/auth_provider.dart';
import 'package:elderly_mobile/presentation/auth/login_screen.dart';
import 'package:elderly_mobile/presentation/health_vitals/health_vitals_provider.dart';
import 'package:elderly_mobile/presentation/mood_journal/mood_journal_provider.dart';

/// Stage 3 Adversarial & Mutant-Killing Tests for 016-production-release-hardening.
void main() {
  setUp(() {
    ApiClient.resetForTesting();
    TelemetryService.instance.resetForTesting();
  });

  tearDown(() {
    TelemetryService.instance.resetForTesting();
  });

  group('Adversarial Mutant-Killing Tests (M5, M6, M7 + Hostile Inputs)', () {
    test('M5: triggers onUnauthorized and wipes tokens if retried request ALSO returns 401 after refresh',
        () async {
      bool unauthorizedTriggered = false;
      int refreshCalls = 0;

      final mockHttp = MockClient((request) async {
        // Every protected endpoint returns 401 even after refresh (e.g., revoked user account)
        return http.Response(jsonEncode({'error': 'account revoked'}), 401);
      });

      final client = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'initial-token',
        initialRefreshToken: 'refresh-token',
        httpClient: mockHttp,
        onRefreshToken: () async {
          refreshCalls++;
          return true; // Refresh appeared to succeed, but server still rejects retry with 401
        },
        onUnauthorized: () {
          unauthorizedTriggered = true;
        },
      );

      await expectLater(
        () => client.get('/patients'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );

      expect(refreshCalls, 1);
      expect(unauthorizedTriggered, isTrue);
      expect(client.authToken, isNull);
    });

    test('M6: exact 15-minute background resume boundary (elapsed == timeout) triggers immediate logout',
        () {
      DateTime fakeNow = DateTime(2026, 12, 22, 12, 0, 0);
      bool timedOut = false;

      final controller = InactivityTimeoutController(
        timeout: const Duration(minutes: 15),
        clock: () => fakeNow,
        onWarningStart: () {},
        onTimeout: () => timedOut = true,
      );

      controller.start();
      controller.handleLifecycleChange(AppLifecycleState.paused);

      // Exact boundary: 15 minutes 0 seconds
      fakeNow = fakeNow.add(const Duration(minutes: 15));
      controller.handleLifecycleChange(AppLifecycleState.resumed);

      expect(timedOut, isTrue);
      controller.dispose();
    });

    test('M7: release telemetry rejects https://10.0.2.2 and https://localhost spoofed loopback hosts',
        () {
      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(
        ingestionUrl: 'https://10.0.2.2:8443/api/v1/telemetry/events',
        appKey: 'prod-key-abc',
        releaseModeOverride: true,
      );
      expect(TelemetryService.instance.isDispatcherActive, isFalse);

      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(
        ingestionUrl: 'https://localhost:8443/api/v1/telemetry/events',
        appKey: 'prod-key-abc',
        releaseModeOverride: true,
      );
      expect(TelemetryService.instance.isDispatcherActive, isFalse);
    });

    test('Hostile URL inputs (non-http schemes, whitespace injection, invalid IPv4) are rejected',
        () {
      expect(AppConfig.validateBaseUrl('javascript://alert(1)'), isNotNull);
      expect(AppConfig.validateBaseUrl('file:///etc/passwd'), isNotNull);
      expect(AppConfig.validateBaseUrl('https://api.kubocare.app /evil'), isNotNull);
      expect(AppConfig.validateBaseUrl('999.999.999.999'), isNotNull);
      expect(AppConfig.validateBaseUrl('https://api.kubocare.app:99999/api/v1'), isNotNull);
    });

    test('Cold-start restoreSession rejects and wipes sessions idle past inactivityTimeout', () async {
      final storage = InMemorySecureTokenStorage();
      final staleTimestamp = DateTime.now()
          .subtract(const Duration(minutes: 20))
          .millisecondsSinceEpoch;
      await storage.saveSession(
        AuthSessionTokens(
          accessToken: 'stale-jwt',
          refreshToken: 'stale-ref',
          userProfileJson: jsonEncode(const UserProfile(
            id: 'u1',
            username: 'clara',
            fullName: 'Clara',
            role: UserRole.visitingCaregiver,
            relation: 'Caregiver',
            phone: '',
            linkedResidentId: '',
          ).toJson()),
          lastActivityEpochMs: staleTimestamp,
        ),
      );

      final repo = HttpAuthRepository(
        apiClient: ApiClient(baseUrl: 'https://api.kubocare.app/api/v1'),
        tokenStorage: storage,
      );

      final restored = await repo.restoreSession(
        inactivityTimeout: const Duration(minutes: 15),
      );
      expect(restored, isNull);
      expect(await storage.readSession(), isNull);
    });

    test('Multi-instance coalesced 401 follower syncs rotated token and logout cannot be resurrected',
        () async {
      int refreshCount = 0;
      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/auth/refresh')) {
          refreshCount++;
          await Future.delayed(const Duration(milliseconds: 25));
          return http.Response(
            jsonEncode({'token': 'rotated-jwt', 'refresh_token': 'rotated-ref'}),
            200,
          );
        }
        if (request.headers['Authorization'] == 'Bearer rotated-jwt') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response(jsonEncode({'error': 'expired'}), 401);
      });

      final storage = InMemorySecureTokenStorage();
      await storage.saveSession(
        AuthSessionTokens(
          accessToken: 'old-jwt',
          refreshToken: 'old-ref',
          lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final clientA = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'old-jwt',
        initialRefreshToken: 'old-ref',
        httpClient: mockHttp,
      );
      final clientB = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'old-jwt',
        initialRefreshToken: 'old-ref',
        httpClient: mockHttp,
      );
      final repo = HttpAuthRepository(apiClient: clientA, tokenStorage: storage);
      ApiClient.configureAuthHandlers(onRefreshToken: () => repo.refreshSession());

      final results = await Future.wait([
        clientA.get('/patients'),
        clientB.get('/moods'),
      ]);
      expect(refreshCount, 1);
      expect(results.every((r) => (r as Map)['ok'] == true), isTrue);

      // Logout clears storage; updateTokens must never resurrect a cleared session.
      await storage.clearSession();
      await storage.updateTokens(accessToken: 'zombie-jwt');
      expect(await storage.readSession(), isNull);
    });

    test('Release telemetry disables dispatch when privacySalt is empty or default dev salt, and PIISanitizer scrubs values', () {
      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(
        ingestionUrl: 'https://telemetry.kubocare.app/api/v1/telemetry/events',
        appKey: 'prod-key-abc',
        privacySalt: '',
        releaseModeOverride: true,
      );
      expect(TelemetryService.instance.isDispatcherActive, isFalse);

      final sanitizer = PIISanitizer(appSalt: 'custom-prod-salt');
      final scrubbed = sanitizer.sanitizeMap({
        'resident_id': 'res-123',
        'message': 'Failed for sarah@example.com with Bearer secretToken123 at https://api.kubocare.app/x?email=a@b.com',
      });
      expect(scrubbed['resident_id'], isNot('res-123'));
      expect(scrubbed['message'], isNot(contains('sarah@example.com')));
      expect(scrubbed['message'], isNot(contains('secretToken123')));
      expect(scrubbed['message'], isNot(contains('email=a@b.com')));
    });

    test('Presentation providers catch ApiException cleanly instead of freezing isLoading', () async {
      final failingClient = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        httpClient: MockClient((_) async => throw const SocketException('offline')),
      );
      final vitalsNotifier = HealthVitalsNotifier(
        repository: HttpHealthVitalsRepository(apiClient: failingClient),
        residentId: 'res-1',
      );
      final moodNotifier = MoodJournalNotifier(
        repository: HttpMoodRepository(apiClient: failingClient),
        residentId: 'res-1',
      );

      await Future.delayed(const Duration(milliseconds: 50));
      expect(vitalsNotifier.state.isLoading, isFalse);
      expect(vitalsNotifier.state.errorMessage, isNotNull);
      expect(moodNotifier.state.isLoading, isFalse);
      expect(moodNotifier.state.errorMessage, isNotNull);
      vitalsNotifier.dispose();
      moodNotifier.dispose();
    });

    testWidgets('GoRouter reactively redirects to LoginScreen on handleUnauthorized()', (tester) async {
      final lockedConfig = AppConfig.fromEnvironment().copyWith(
        allowDevTools: false,
        useMockData: true,
      );
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appConfigProvider.overrideWith((ref) => AppConfigNotifier(lockedConfig)),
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

      // Sign in -> should redirect away from LoginScreen to /portal
      final signInFuture = container.read(authProvider.notifier).selectDemoProfile('user_sarah');
      await tester.pump(const Duration(seconds: 1));
      await signInFuture;
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsNothing);

      // Unrecoverable 401 -> GoRouter refreshListenable redirects immediately back to LoginScreen
      final unauthFuture = container.read(authProvider.notifier).handleUnauthorized();
      await tester.pump(const Duration(milliseconds: 100));
      await unauthFuture;
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  });
}
