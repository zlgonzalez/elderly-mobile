import 'package:flutter/foundation.dart';
import 'config/telemetry_config_manager.dart';
import 'interceptors/crash_interceptor.dart';
import 'models/device_environment_info.dart';
import 'models/telemetry_event.dart';
import 'privacy/pii_sanitizer.dart';
import 'queue/batch_dispatcher.dart';
import 'queue/bounded_ring_buffer.dart';

class TelemetryService {
  static const int maxStagedEvents = 500;
  static final TelemetryService instance = TelemetryService._internal();

  TelemetryService._internal() {
    configManager = TelemetryConfigManager();
    buffer = BoundedRingBuffer();
    sanitizer = PIISanitizer();
  }

  late TelemetryConfigManager configManager;
  late final BoundedRingBuffer buffer;
  PIISanitizer sanitizer = PIISanitizer();
  BatchDispatcher? dispatcher;
  CrashInterceptor? _crashInterceptor;
  bool _initialized = false;
  final List<TelemetryEvent> _stagedEvents = [];

  bool get isInitialized => _initialized;
  bool get isDispatcherActive => dispatcher != null;

  static bool _isValidProductionEndpoint(String url) {
    final lower = url.trim().toLowerCase();
    if (!lower.startsWith('https://')) return false;
    final uri = Uri.tryParse(lower);
    if (uri == null || uri.host.isEmpty) return false;
    if (uri.host == '127.0.0.1' ||
        uri.host == 'localhost' ||
        uri.host == '10.0.2.2') {
      return false;
    }
    return true;
  }

  void initialize({
    String appVersion = '1.0.0+1',
    String ingestionUrl = '',
    String appKey = '',
    String privacySalt = '',
    String Function()? authTokenProvider,
    void Function(TelemetryEvent event)? onEventCaptured,
    bool? releaseModeOverride,
  }) {
    if (_initialized) return;
    _initialized = true;

    final isRelease = releaseModeOverride ?? !kDebugMode;
    final cleanUrl = ingestionUrl.trim();
    final cleanKey = appKey.trim();
    final cleanSalt = privacySalt.trim();

    if (cleanSalt.isNotEmpty) {
      sanitizer = PIISanitizer(appSalt: cleanSalt);
    }

    // FR-015 & FR-018: Never default to 127.0.0.1, dev-telemetry-app-key, or hardcoded salt in release builds.
    final canDispatch = isRelease
        ? (_isValidProductionEndpoint(cleanUrl) &&
            cleanKey.isNotEmpty &&
            cleanKey != 'dev-telemetry-app-key' &&
            cleanSalt.isNotEmpty &&
            cleanSalt != PIISanitizer.defaultDevSalt)
        : (cleanUrl.isNotEmpty && cleanKey.isNotEmpty);

    if (canDispatch) {
      dispatcher = BatchDispatcher(
        buffer: buffer,
        configManager: configManager,
        ingestionUrl: cleanUrl,
        appKey: cleanKey,
        authTokenProvider: authTokenProvider,
      );
      dispatcher?.start();
    } else {
      dispatcher = null;
      if (kDebugMode) {
        debugPrint(
          '[TelemetryService] Telemetry dispatcher disabled (unconfigured or non-HTTPS endpoint).',
        );
      }
    }

    _crashInterceptor = CrashInterceptor(
      appVersion: appVersion,
      deviceInfoProvider: () => DeviceEnvironmentInfo.collectCurrent(),
      onCrashCaptured: (event) {
        recordEvent(event);
        onEventCaptured?.call(event);
      },
    );

    _crashInterceptor?.initialize();
  }

  bool recordEvent(TelemetryEvent event) {
    // 1. Evaluate sampling gate & category enablement
    if (!configManager.shouldSample(event.category)) {
      return false; // Throttled / disabled at source
    }

    // 2. Apply Zero-PII sanitization and pseudonymization to payload
    final sanitizedPayload = sanitizer.sanitizeMap(event.payload);
    final sanitizedEvent = TelemetryEvent(
      eventId: event.eventId,
      timestamp: event.timestamp,
      appVersion: event.appVersion,
      deviceInfo: event.deviceInfo,
      category: event.category,
      traceId: event.traceId,
      spanId: event.spanId,
      eventName: event.eventName,
      payload: sanitizedPayload,
    );

    if (kDebugMode) {
      debugPrint(
          '[TELEMETRY] [${sanitizedEvent.category.value}] ${sanitizedEvent.eventName}');
    }

    // FR-017: Strictly cap in-memory staging queue with FIFO ring eviction.
    while (_stagedEvents.length >= maxStagedEvents) {
      _stagedEvents.removeAt(0);
    }
    _stagedEvents.add(sanitizedEvent);
    buffer.enqueue(sanitizedEvent);
    dispatcher?.onEventEnqueued();
    return true;
  }

  List<TelemetryEvent> get stagedEvents => List.unmodifiable(_stagedEvents);

  void clearStagedEvents() {
    _stagedEvents.clear();
    buffer.clear();
  }

  void dispose() {
    _crashInterceptor?.dispose();
    _crashInterceptor = null;
    dispatcher?.dispose();
    dispatcher = null;
    configManager.dispose();
    configManager = TelemetryConfigManager();
    _initialized = false;
  }

  @visibleForTesting
  void resetForTesting() {
    _crashInterceptor?.dispose();
    _crashInterceptor = null;
    dispatcher?.dispose();
    dispatcher = null;
    _stagedEvents.clear();
    buffer.clear();
    sanitizer = PIISanitizer();
    _initialized = false;
  }
}
