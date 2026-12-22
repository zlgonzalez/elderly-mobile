import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/core/config/app_config.dart';

void main() {
  setUp(() {
    AppConfigStorage.clearForTesting();
  });

  group('AppConfig Security Hardening (FR-002, FR-003, FR-004, FR-014)', () {
    test('FR-003: setEnvironment rejects non-HTTPS custom URLs for UAT and Production', () {
      final notifier = AppConfigNotifier(
        AppConfig.fromEnvironment(AppEnvironment.local).copyWith(
          allowDevTools: true,
        ),
      );

      expect(
        () => notifier.setEnvironment(
          AppEnvironment.uat,
          customBaseUrl: 'http://uat.example.com/api/v1',
        ),
        throwsA(isA<ArgumentError>()),
      );

      expect(
        () => notifier.setEnvironment(
          AppEnvironment.production,
          customBaseUrl: 'http://api.kubocare.app/api/v1',
        ),
        throwsA(isA<ArgumentError>()),
      );

      notifier.setEnvironment(
        AppEnvironment.uat,
        customBaseUrl: 'https://uat-api.kubocare.app/api/v1',
      );
      expect(notifier.state.apiBaseUrl, 'https://uat-api.kubocare.app/api/v1');
    });

    test('FR-003: validateBaseUrl enforces https:// when requireHttps is true', () {
      expect(
        AppConfig.validateBaseUrl('http://api.kubocare.app/api/v1',
            requireHttps: true),
        isNotNull,
      );
      expect(
        AppConfig.validateBaseUrl('https://api.kubocare.app/api/v1',
            requireHttps: true),
        isNull,
      );
    });

    test('FR-004: setCustomBaseUrl throws StateError when allowDevTools is false', () async {
      final notifier = AppConfigNotifier(
        AppConfig.fromEnvironment(AppEnvironment.local).copyWith(
          allowDevTools: false,
        ),
      );

      expect(notifier.state.isDevToolsEnabled, isFalse);
      await expectLater(
        () => notifier.setCustomBaseUrl('https://other.example.com/api/v1'),
        throwsA(isA<StateError>()),
      );
    });

    test('FR-014: GEMINI_API_KEY configuration is completely removed from lib/', () {
      final configSource =
          File('lib/core/config/app_config.dart').readAsStringSync();
      expect(configSource, isNot(contains('GEMINI_API_KEY')));
      expect(configSource, isNot(contains('geminiApiKey')));
    });

    test('FR-011: inactivityTimeout defaults to 15 minutes and clamps invalid values', () {
      final config = AppConfig.fromEnvironment();
      expect(config.inactivityTimeout, const Duration(minutes: 15));

      final invalid = config.copyWith(inactivityTimeoutMinutes: 0);
      expect(invalid.inactivityTimeout, const Duration(minutes: 15));
    });
  });
}
