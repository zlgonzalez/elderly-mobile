import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Persistent local storage for runtime server connection settings (debug builds only).
/// Uses Hive box `app_settings` on device and falls back to in-memory storage in test environments.
class AppConfigStorage {
  static const String _boxName = 'app_settings';
  static const String _customBaseUrlKey = 'custom_base_url';

  static String? _memoryCustomBaseUrl;

  /// Initializes Hive and opens the settings box prior to `runApp`.
  static Future<void> init() async {
    try {
      await Hive.initFlutter();
      final box = await Hive.openBox<dynamic>(_boxName);
      final saved = box.get(_customBaseUrlKey);
      if (saved is String && saved.trim().isNotEmpty) {
        _memoryCustomBaseUrl = AppConfig.normalizeBaseUrl(saved);
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AppConfigStorage] Hive init fallback to memory: $e');
      }
    }
  }

  /// Reads the currently persisted custom base URL override, if any.
  static String? getCustomBaseUrl() {
    try {
      if (Hive.isBoxOpen(_boxName)) {
        final box = Hive.box<dynamic>(_boxName);
        final val = box.get(_customBaseUrlKey);
        if (val is String && val.trim().isNotEmpty) {
          return val;
        }
        return _memoryCustomBaseUrl;
      }
    } catch (_) {}
    return _memoryCustomBaseUrl;
  }

  /// Persists or clears the custom base URL override on the device.
  static Future<void> saveCustomBaseUrl(String? url) async {
    final cleaned = (url != null && url.trim().isNotEmpty)
        ? AppConfig.normalizeBaseUrl(url)
        : null;
    _memoryCustomBaseUrl = cleaned;
    try {
      if (Hive.isBoxOpen(_boxName)) {
        final box = Hive.box<dynamic>(_boxName);
        if (cleaned == null) {
          await box.delete(_customBaseUrlKey);
        } else {
          await box.put(_customBaseUrlKey, cleaned);
        }
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[AppConfigStorage] Failed to persist custom base URL: $e');
      }
    }
  }

  /// Resets in-memory storage state for unit and widget tests.
  @visibleForTesting
  static void clearForTesting() {
    _memoryCustomBaseUrl = null;
  }
}

/// Supported deployment environments
enum AppEnvironment {
  local,
  uat,
  production;

  static AppEnvironment fromString(String val) {
    switch (val.toLowerCase().trim()) {
      case 'uat':
      case 'staging':
        return AppEnvironment.uat;
      case 'prod':
      case 'production':
        return AppEnvironment.production;
      case 'local':
      case 'dev':
      case 'development':
      default:
        return AppEnvironment.local;
    }
  }

  String get displayName {
    switch (this) {
      case AppEnvironment.local:
        return 'Local Dev';
      case AppEnvironment.uat:
        return 'UAT / Staging';
      case AppEnvironment.production:
        return 'Production';
    }
  }

  /// Whether this environment requires encrypted `https://` transport.
  bool get requiresHttps => this != AppEnvironment.local || kReleaseMode;
}

/// Centralized application configuration.
/// Values are configured at compile time via `--dart-define`; runtime overrides
/// are strictly restricted to debug builds when `isDevToolsEnabled` is true.
class AppConfig {
  final AppEnvironment environment;
  final String apiBaseUrl;
  final String? customBaseUrl;
  final String authServiceUrl;
  final String careServiceUrl;
  final String aiServiceUrl;
  final bool useMockData;
  final bool allowDevTools;
  final String telemetryIngestionUrl;
  final String telemetryAppKey;
  final String telemetryPrivacySalt;
  final int inactivityTimeoutMinutes;

  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    this.customBaseUrl,
    required this.authServiceUrl,
    required this.careServiceUrl,
    required this.aiServiceUrl,
    required this.useMockData,
    this.allowDevTools = false,
    this.telemetryIngestionUrl = '',
    this.telemetryAppKey = '',
    this.telemetryPrivacySalt = '',
    this.inactivityTimeoutMinutes = 15,
  });

  /// Developer surfaces (`DemoLoginScreen`, `ServerSettingsModal`) are strictly
  /// gated behind BOTH `kDebugMode` AND `allowDevTools`.
  bool get isDevToolsEnabled => kDebugMode && allowDevTools;

  /// Whether a user-specified custom base URL override is currently active.
  bool get isCustomUrlActive =>
      isDevToolsEnabled &&
      customBaseUrl != null &&
      customBaseUrl!.trim().isNotEmpty;

  /// Standard timeout for enqueueing/polling asynchronous regimen batch jobs.
  static const Duration batchRequestTimeout = Duration(seconds: 15);

  /// Active-job polling cadence while a resident has an in-flight batch job.
  static const Duration batchPollInterval = Duration(seconds: 3);

  /// Legacy synchronous timeout budget.
  static const Duration regimenRequestTimeout = Duration(seconds: 75);

  /// Default caregiver inactivity timeout duration.
  Duration get inactivityTimeout => Duration(
        minutes: inactivityTimeoutMinutes < 1 ? 15 : inactivityTimeoutMinutes,
      );

  /// The default platform base URL for the current environment (ignoring custom overrides).
  String get defaultBaseUrl => resolveDefaultBaseUrl(environment);

  /// Resolves the default base URL for local environment based on platform:
  /// - Android routes to host machine via `http://127.0.0.1:8080/api/v1` (with `10.0.2.2` debug fallback)
  /// - iOS Simulator / macOS / Web routes to host via `http://localhost:8080/api/v1`
  static String defaultLocalHostUrl() {
    if (kIsWeb) {
      return 'http://localhost:8080/api/v1';
    }
    try {
      if (Platform.isAndroid) {
        return 'http://127.0.0.1:8080/api/v1';
      }
    } catch (_) {}
    return 'http://localhost:8080/api/v1';
  }

  /// Resolves the default base URL for a given environment before custom runtime overrides.
  static String resolveDefaultBaseUrl([AppEnvironment? env]) {
    const rawEnv = String.fromEnvironment('ENVIRONMENT', defaultValue: '');
    final activeEnv = env ??
        (rawEnv.isEmpty && kReleaseMode
            ? AppEnvironment.production
            : AppEnvironment.fromString(rawEnv.isEmpty ? 'local' : rawEnv));
    const explicitBaseUrl =
        String.fromEnvironment('API_BASE_URL', defaultValue: '');

    if (explicitBaseUrl.isNotEmpty) {
      final normalized = normalizeBaseUrl(explicitBaseUrl);
      if (activeEnv.requiresHttps &&
          !normalized.toLowerCase().startsWith('https://')) {
        throw ArgumentError(
          'Non-debug environment (${activeEnv.name}) requires an https:// API_BASE_URL',
        );
      }
      return normalized;
    }
    switch (activeEnv) {
      case AppEnvironment.local:
        return defaultLocalHostUrl();
      case AppEnvironment.uat:
        return 'https://uat-api.kubonorth.com/api/v1';
      case AppEnvironment.production:
        return 'https://api.kubonorth.com/api/v1';
    }
  }

  /// Normalizes a user-provided URL or shorthand IP/hostname into a canonical base URL.
  static String normalizeBaseUrl(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return '';

    final lower = trimmed.toLowerCase();
    final hasHttpScheme =
        lower.startsWith('http://') || lower.startsWith('https://');
    final hasAnyScheme = trimmed.contains('://');

    if (hasAnyScheme && !hasHttpScheme) {
      return trimmed;
    }

    final isShorthand = !hasHttpScheme;
    final candidate = isShorthand ? 'http://$trimmed' : trimmed;

    final uri = Uri.tryParse(candidate);
    if (uri == null || uri.host.isEmpty) {
      return trimmed;
    }

    final scheme = uri.scheme.toLowerCase();
    final host = uri.host;

    String portSegment = '';
    if (uri.hasPort) {
      if ((scheme == 'http' && uri.port != 80) ||
          (scheme == 'https' && uri.port != 443)) {
        portSegment = ':${uri.port}';
      }
    } else if (isShorthand) {
      portSegment = ':8080';
    }

    String cleanPath = uri.path.trim();
    while (cleanPath.endsWith('/')) {
      cleanPath = cleanPath.substring(0, cleanPath.length - 1);
    }
    if (cleanPath.isEmpty) {
      cleanPath = '/api/v1';
    } else if (!cleanPath.startsWith('/')) {
      cleanPath = '/$cleanPath';
    }

    return '$scheme://$host$portSegment$cleanPath';
  }

  /// Validates a user-provided base URL or shorthand IP/host.
  /// Returns `null` if valid, or a user-facing error message if invalid.
  static String? validateBaseUrl(String? rawInput, {bool? requireHttps}) {
    if (rawInput == null || rawInput.trim().isEmpty) {
      return 'Please enter a server IP address or base URL';
    }

    final trimmed = rawInput.trim();
    if (trimmed.contains(' ')) {
      return 'Server URL cannot contain spaces';
    }

    final lower = trimmed.toLowerCase();
    final hasHttpScheme =
        lower.startsWith('http://') || lower.startsWith('https://');
    final hasAnyScheme = trimmed.contains('://');

    if (hasAnyScheme && !hasHttpScheme) {
      return 'URL must use http:// or https://';
    }

    final mustUseHttps = requireHttps ?? kReleaseMode;
    if (mustUseHttps && !lower.startsWith('https://')) {
      return 'Non-debug and production builds require https:// URLs';
    }

    final candidate = hasHttpScheme ? trimmed : 'http://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) {
      return 'Please enter a valid host or IP address (e.g. 192.168.1.50)';
    }

    final host = uri.host;
    final validHostPattern = RegExp(r'^[a-zA-Z0-9.-]+$');
    if (!validHostPattern.hasMatch(host) ||
        host.startsWith('.') ||
        host.endsWith('.') ||
        host.contains('..')) {
      return 'Invalid host or IP address format';
    }

    final ipv4Candidate = RegExp(r'^\d+(\.\d+)*$');
    if (ipv4Candidate.hasMatch(host)) {
      final parts = host.split('.');
      if (parts.length != 4) {
        return 'IPv4 address must have 4 numbers separated by dots (e.g. 192.168.1.50)';
      }
      for (final part in parts) {
        final octet = int.tryParse(part);
        if (octet == null || octet < 0 || octet > 255) {
          return 'Each IPv4 number must be between 0 and 255';
        }
      }
    }

    if (uri.hasPort && (uri.port <= 0 || uri.port > 65535)) {
      return 'Port must be between 1 and 65535';
    }

    return null;
  }

  /// Factory loading values from environment / compile-time definitions and debug-only persisted overrides.
  factory AppConfig.fromEnvironment([
    AppEnvironment? overrideEnv,
    String? customBaseUrlOverride,
  ]) {
    const rawEnv = String.fromEnvironment('ENVIRONMENT', defaultValue: '');
    final activeEnv = overrideEnv ??
        (rawEnv.isEmpty && kReleaseMode
            ? AppEnvironment.production
            : AppEnvironment.fromString(rawEnv.isEmpty ? 'local' : rawEnv));

    const definedAllowDevTools = bool.fromEnvironment(
      'ALLOW_DEV_TOOLS',
      defaultValue: true,
    );
    final effectiveAllowDevTools = kDebugMode && definedAllowDevTools;

    final persistedCustomUrl = effectiveAllowDevTools
        ? (customBaseUrlOverride ?? AppConfigStorage.getCustomBaseUrl())
        : null;
    final normalizedCustom =
        (persistedCustomUrl != null && persistedCustomUrl.trim().isNotEmpty)
            ? normalizeBaseUrl(persistedCustomUrl)
            : null;
    final requiresHttps = activeEnv.requiresHttps;
    final hasCustom = normalizedCustom != null &&
        (!requiresHttps ||
            normalizedCustom.toLowerCase().startsWith('https://'));

    final resolvedBaseUrl =
        hasCustom ? normalizedCustom : resolveDefaultBaseUrl(activeEnv);

    const definedUseMockData = bool.fromEnvironment(
      'USE_MOCK_DATA',
      defaultValue: false,
    );
    final effectiveUseMockData = kReleaseMode ? false : definedUseMockData;

    const explicitAiUrl =
        String.fromEnvironment('AI_SERVICE_URL', defaultValue: '');
    String resolvedAiUrl = resolvedBaseUrl;
    if (explicitAiUrl.isNotEmpty) {
      final normalizedAi = normalizeBaseUrl(explicitAiUrl);
      if (requiresHttps && !normalizedAi.toLowerCase().startsWith('https://')) {
        throw ArgumentError(
          'Non-debug environment (${activeEnv.name}) requires an https:// AI_SERVICE_URL',
        );
      }
      resolvedAiUrl = normalizedAi;
    }

    const telemetryIngestionUrl = String.fromEnvironment(
      'TELEMETRY_INGESTION_URL',
      defaultValue: '',
    );
    const telemetryAppKey = String.fromEnvironment(
      'TELEMETRY_APP_KEY',
      defaultValue: '',
    );
    const telemetryPrivacySalt = String.fromEnvironment(
      'TELEMETRY_PRIVACY_SALT',
      defaultValue: '',
    );
    const rawTimeoutMinutes = int.fromEnvironment(
      'INACTIVITY_TIMEOUT_MINUTES',
      defaultValue: 15,
    );
    final inactivityTimeoutMinutes =
        rawTimeoutMinutes < 1 ? 15 : rawTimeoutMinutes;

    return AppConfig(
      environment: activeEnv,
      apiBaseUrl: resolvedBaseUrl,
      customBaseUrl: hasCustom ? resolvedBaseUrl : null,
      authServiceUrl: resolvedBaseUrl,
      careServiceUrl: resolvedBaseUrl,
      aiServiceUrl: resolvedAiUrl,
      useMockData: effectiveUseMockData,
      allowDevTools: effectiveAllowDevTools,
      telemetryIngestionUrl: telemetryIngestionUrl,
      telemetryAppKey: telemetryAppKey,
      telemetryPrivacySalt: telemetryPrivacySalt,
      inactivityTimeoutMinutes: inactivityTimeoutMinutes,
    );
  }

  AppConfig copyWith({
    AppEnvironment? environment,
    String? apiBaseUrl,
    String? customBaseUrl,
    bool clearCustomBaseUrl = false,
    String? authServiceUrl,
    String? careServiceUrl,
    String? aiServiceUrl,
    bool? useMockData,
    bool? allowDevTools,
    String? telemetryIngestionUrl,
    String? telemetryAppKey,
    String? telemetryPrivacySalt,
    int? inactivityTimeoutMinutes,
  }) {
    return AppConfig(
      environment: environment ?? this.environment,
      apiBaseUrl: apiBaseUrl ?? this.apiBaseUrl,
      customBaseUrl:
          clearCustomBaseUrl ? null : (customBaseUrl ?? this.customBaseUrl),
      authServiceUrl: authServiceUrl ?? this.authServiceUrl,
      careServiceUrl: careServiceUrl ?? this.careServiceUrl,
      aiServiceUrl: aiServiceUrl ?? this.aiServiceUrl,
      useMockData: useMockData ?? this.useMockData,
      allowDevTools: allowDevTools ?? this.allowDevTools,
      telemetryIngestionUrl:
          telemetryIngestionUrl ?? this.telemetryIngestionUrl,
      telemetryAppKey: telemetryAppKey ?? this.telemetryAppKey,
      telemetryPrivacySalt: telemetryPrivacySalt ?? this.telemetryPrivacySalt,
      inactivityTimeoutMinutes:
          inactivityTimeoutMinutes ?? this.inactivityTimeoutMinutes,
    );
  }
}

/// Dynamic StateNotifier to allow changing environment and base URL at runtime (debug-gated).
class AppConfigNotifier extends StateNotifier<AppConfig> {
  final VoidCallback? _onBaseUrlChanged;

  AppConfigNotifier([
    AppConfig? initialConfig,
    VoidCallback? onBaseUrlChanged,
  ])  : _onBaseUrlChanged = onBaseUrlChanged,
        super(initialConfig ?? AppConfig.fromEnvironment());

  void setEnvironment(AppEnvironment env, {String? customBaseUrl}) {
    final requiresHttps = env.requiresHttps;
    if (customBaseUrl != null && customBaseUrl.trim().isNotEmpty) {
      if (!state.isDevToolsEnabled) {
        throw StateError('Custom base URL overrides are disabled in release builds');
      }
      final normalized = AppConfig.normalizeBaseUrl(customBaseUrl);
      if (requiresHttps && !normalized.toLowerCase().startsWith('https://')) {
        throw ArgumentError(
          'Non-debug environment (${env.name}) requires https:// URLs',
        );
      }
      final previousUrl = state.apiBaseUrl;
      AppConfigStorage.saveCustomBaseUrl(normalized);
      final newConfig = AppConfig.fromEnvironment(env, normalized);
      state = newConfig.copyWith(
        apiBaseUrl: normalized,
        customBaseUrl: normalized,
        authServiceUrl: normalized,
        careServiceUrl: normalized,
        aiServiceUrl: normalized,
      );
      if (previousUrl != normalized) {
        _onBaseUrlChanged?.call();
      }
    } else {
      final previousUrl = state.apiBaseUrl;
      final defaultUrl = AppConfig.resolveDefaultBaseUrl(env);
      if (requiresHttps && !defaultUrl.toLowerCase().startsWith('https://')) {
        throw ArgumentError(
          'Non-debug environment (${env.name}) requires https:// URLs',
        );
      }
      state = state.copyWith(
        environment: env,
        apiBaseUrl: defaultUrl,
        clearCustomBaseUrl: true,
        authServiceUrl: defaultUrl,
        careServiceUrl: defaultUrl,
        aiServiceUrl: defaultUrl,
      );
      if (previousUrl != defaultUrl) {
        _onBaseUrlChanged?.call();
      }
    }
  }

  Future<void> setCustomBaseUrl(String url) async {
    if (!state.isDevToolsEnabled) {
      throw StateError('Custom base URL overrides are disabled in release builds');
    }
    final normalized = AppConfig.normalizeBaseUrl(url);
    final requiresHttps = state.environment.requiresHttps;
    if (requiresHttps && !normalized.toLowerCase().startsWith('https://')) {
      throw ArgumentError('Non-debug and production builds require https:// URLs');
    }
    final previousUrl = state.apiBaseUrl;
    await AppConfigStorage.saveCustomBaseUrl(normalized);
    state = state.copyWith(
      apiBaseUrl: normalized,
      customBaseUrl: normalized,
      authServiceUrl: normalized,
      careServiceUrl: normalized,
      aiServiceUrl: normalized,
    );
    if (previousUrl != normalized) {
      _onBaseUrlChanged?.call();
    }
  }

  Future<void> resetBaseUrl() async {
    final previousUrl = state.apiBaseUrl;
    await AppConfigStorage.saveCustomBaseUrl(null);
    final defaultUrl = AppConfig.resolveDefaultBaseUrl(state.environment);
    state = state.copyWith(
      apiBaseUrl: defaultUrl,
      clearCustomBaseUrl: true,
      authServiceUrl: defaultUrl,
      careServiceUrl: defaultUrl,
      aiServiceUrl: defaultUrl,
    );
    if (previousUrl != defaultUrl) {
      _onBaseUrlChanged?.call();
    }
  }

  void setUseMockData(bool useMock) {
    if (kReleaseMode) return;
    state = state.copyWith(useMockData: useMock);
  }
}

/// Global Riverpod provider for application configuration
final appConfigProvider =
    StateNotifierProvider<AppConfigNotifier, AppConfig>((ref) {
  return AppConfigNotifier();
});
