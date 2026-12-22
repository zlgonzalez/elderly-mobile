import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:elderly_mobile/core/config/app_config.dart';
import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/core/telemetry/config/telemetry_category.dart';
import 'package:elderly_mobile/core/telemetry/models/device_environment_info.dart';
import 'package:elderly_mobile/core/telemetry/models/telemetry_event.dart';
import 'package:elderly_mobile/core/telemetry/telemetry_service.dart';
import 'package:elderly_mobile/data/repositories/http_auth_repository.dart';
import 'package:elderly_mobile/data/repositories/http_resident_repository.dart';
import 'package:elderly_mobile/data/repositories/http_mood_repository.dart';
import 'package:elderly_mobile/data/repositories/http_memory_repository.dart';
import 'package:elderly_mobile/data/repositories/http_health_vitals_repository.dart';
import 'package:elderly_mobile/data/repositories/http_meal_repository.dart';
import 'package:elderly_mobile/data/repositories/http_montessori_repository.dart';
import 'package:elderly_mobile/data/repositories/http_ai_assistant_repository.dart';
import 'package:elderly_mobile/data/repositories/http_care_tasks_repository.dart';

/// Pre-implementation black-box spec integration tests for
/// 016-production-release-hardening (US1–US4, FR-001–FR-026).
void main() {
  group('US1: Fail-Closed Auth & Live Mode Repositories (FR-001, FR-003, FR-024)', () {
    ApiClient makeFailingClient() {
      final mockHttp = MockClient((_) async {
        throw const SocketException('Simulated network unreachable');
      });
      return ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        httpClient: mockHttp,
        requestTimeout: const Duration(seconds: 2),
      );
    }

    test('FR-001: HttpAuthRepository never authenticates via mock fallback on network failure', () async {
      final repo = HttpAuthRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.loginWithCredentials('sarah', 'password123'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpResidentRepository never returns mock fixtures on network failure', () async {
      final repo = HttpResidentRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.listResidents(),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpCareTasksRepository never returns mock fixtures on network failure', () async {
      final repo = HttpCareTasksRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getTasks('res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpHealthVitalsRepository never returns mock fixtures on network failure', () async {
      final repo = HttpHealthVitalsRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getVitals('res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpMealRepository never returns mock fixtures on network failure', () async {
      final repo = HttpMealRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getTodayMeals('res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpMemoryRepository never returns mock fixtures on network failure', () async {
      final repo = HttpMemoryRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getMemories('res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpMoodRepository never returns mock fixtures on network failure', () async {
      final repo = HttpMoodRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getMoods('res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpMontessoriRepository never returns mock fixtures on network failure', () async {
      final repo = HttpMontessoriRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getActivities(),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-001: HttpAiAssistantRepository never returns mock fixtures on network failure', () async {
      final repo = HttpAiAssistantRepository(apiClient: makeFailingClient());
      await expectLater(
        () => repo.getResponse('How is sleep?', residentContext: 'res-1'),
        throwsA(isA<ApiException>()),
      );
    });

    test('FR-024: ApiClient has no hardcoded default institution UUID', () {
      final client = ApiClient(baseUrl: 'https://api.kubocare.app/api/v1');
      expect(client.activeInstitutionId, isNull);
    });

    test('FR-003: Non-debug environments enforce https:// URLs', () {
      expect(
        AppConfig.resolveDefaultBaseUrl(AppEnvironment.uat).startsWith('https://'),
        isTrue,
      );
      expect(
        AppConfig.resolveDefaultBaseUrl(AppEnvironment.production).startsWith('https://'),
        isTrue,
      );
    });
  });

  group('US3: PHI Platform Hardening & Bounded Telemetry (FR-002, FR-012, FR-013, FR-017)', () {
    test('FR-002 & FR-012: AndroidManifest disables cleartext traffic and backups globally', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android:usesCleartextTraffic="false"'));
      expect(manifest, contains('android:allowBackup="false"'));
    });

    test('FR-002: Debug-only network_security_config permits loopback cleartext only', () {
      final debugNetCfg = File('android/app/src/debug/res/xml/network_security_config.xml');
      expect(debugNetCfg.existsSync(), isTrue);
      final content = debugNetCfg.readAsStringSync();
      expect(content, contains('10.0.2.2'));
      expect(content, contains('127.0.0.1'));
      expect(content, contains('localhost'));
    });

    test('FR-013: iOS SceneDelegate implements app-switcher privacy overlay', () {
      final sceneDelegate = File('ios/Runner/SceneDelegate.swift').readAsStringSync();
      expect(sceneDelegate, contains('sceneWillResignActive'));
      expect(sceneDelegate, contains('sceneDidBecomeActive'));
    });

    test('FR-017: TelemetryService stagedEvents queue is strictly bounded at <= 500 events', () {
      final service = TelemetryService.instance;
      service.clearStagedEvents();
      final deviceInfo = DeviceEnvironmentInfo.collectCurrent();
      for (int i = 0; i < 650; i++) {
        service.recordEvent(
          TelemetryEvent(
            eventId: TelemetryEvent.generateUuidV4(),
            timestamp: DateTime.now().toUtc(),
            appVersion: '1.0.0+1',
            deviceInfo: deviceInfo,
            category: TelemetryCategory.crashAndExceptions,
            eventName: 'event_$i',
            payload: {'idx': i},
          ),
        );
      }
      expect(service.stagedEvents.length, lessThanOrEqualTo(500));
      service.clearStagedEvents();
    });
  });

  group('US4: Store Identity, Flavors, Signing & Release CI/CD (FR-019–FR-023, FR-026)', () {
    test('FR-019 & FR-020: Android build.gradle.kts uses com.kubocare.app and dev/uat/prod flavors', () {
      final gradle = File('android/app/build.gradle.kts').readAsStringSync();
      expect(gradle, isNot(contains('com.example.elderly_mobile')));
      expect(gradle, contains('com.kubocare.app'));
      expect(gradle, contains('productFlavors'));
      expect(gradle, contains('create("dev")'));
      expect(gradle, contains('create("uat")'));
      expect(gradle, contains('create("prod")'));
    });

    test('FR-019 & FR-002: iOS Info.plist uses APP_DISPLAY_NAME and enforces strict ATS', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
      expect(plist, contains('APP_DISPLAY_NAME'));
    });

    test('FR-022: Makefile release targets include obfuscation and split debug symbols', () {
      final makefile = File('Makefile').readAsStringSync();
      expect(makefile, contains('--obfuscate'));
      expect(makefile, contains('--split-debug-info='));
      expect(makefile, contains('USE_MOCK_DATA=false'));
    });

    test('FR-026: GitHub Actions release workflow exists with Android and iOS build jobs', () {
      final workflow = File('.github/workflows/release.yml');
      expect(workflow.existsSync(), isTrue);
      final content = workflow.readAsStringSync();
      expect(content, contains('build-android'));
      expect(content, contains('build-ios'));
      expect(content, contains('flutter build appbundle'));
      expect(content, contains('flutter build ipa'));
    });
  });
}
