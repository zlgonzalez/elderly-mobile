import 'package:flutter_test/flutter_test.dart';
import 'package:elderly_mobile/core/telemetry/config/telemetry_category.dart';
import 'package:elderly_mobile/core/telemetry/models/device_environment_info.dart';
import 'package:elderly_mobile/core/telemetry/models/telemetry_event.dart';
import 'package:elderly_mobile/core/telemetry/telemetry_service.dart';
import 'package:elderly_mobile/main.dart';

void main() {
  tearDown(() {
    TelemetryService.instance.resetForTesting();
  });

  group('Production Telemetry Hardening (FR-015, FR-016, FR-017, FR-018)', () {
    test('FR-015: Release mode disables dispatcher when unconfigured or using localhost/dev key', () {
      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(
        ingestionUrl: 'http://127.0.0.1:8080/api/v1/telemetry/events',
        appKey: 'dev-telemetry-app-key',
        releaseModeOverride: true,
      );
      expect(TelemetryService.instance.isDispatcherActive, isFalse);

      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(
        ingestionUrl: 'https://telemetry.kubocare.app/api/v1/telemetry/events',
        appKey: 'prod-key-123',
        privacySalt: 'prod-hmac-salt-v1',
        releaseModeOverride: true,
      );
      expect(TelemetryService.instance.isDispatcherActive, isTrue);
    });

    test('FR-016: buildChainedPlatformErrorHandler forwards non-font async errors to previous handler', () {
      Object? capturedError;
      final chained = buildChainedPlatformErrorHandler((error, stack) {
        capturedError = error;
        return true;
      });

      // Font errors are filtered and return true without invoking crash handler
      expect(
        chained(Exception('google_fonts failed to load'), StackTrace.current),
        isTrue,
      );
      expect(capturedError, isNull);

      // Real async exceptions are forwarded to CrashInterceptor
      final realErr = StateError('Uncaught clinical async failure');
      expect(chained(realErr, StackTrace.current), isTrue);
      expect(capturedError, same(realErr));
    });

    test('FR-017: stagedEvents enforces FIFO ring eviction at maxStagedEvents (500)', () {
      TelemetryService.instance.resetForTesting();
      final info = DeviceEnvironmentInfo.collectCurrent();
      for (int i = 0; i < 600; i++) {
        TelemetryService.instance.recordEvent(
          TelemetryEvent(
            eventId: TelemetryEvent.generateUuidV4(),
            timestamp: DateTime.now().toUtc(),
            appVersion: '1.0.0+1',
            deviceInfo: info,
            category: TelemetryCategory.crashAndExceptions,
            eventName: 'evt_$i',
            payload: {'seq': i},
          ),
        );
      }

      final staged = TelemetryService.instance.stagedEvents;
      expect(staged.length, TelemetryService.maxStagedEvents);
      expect(staged.first.eventName, 'evt_100');
      expect(staged.last.eventName, 'evt_599');
    });

    test('FR-018: injected build-time HMAC privacySalt changes pseudonymized digest', () {
      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(privacySalt: 'salt-environment-alpha');
      final hashA = TelemetryService.instance.sanitizer.hashIdentifier('caregiver-42');

      TelemetryService.instance.resetForTesting();
      TelemetryService.instance.initialize(privacySalt: 'salt-environment-beta');
      final hashB = TelemetryService.instance.sanitizer.hashIdentifier('caregiver-42');

      expect(hashA, isNotEmpty);
      expect(hashB, isNotEmpty);
      expect(hashA, isNot(equals(hashB)));
    });
  });
}
