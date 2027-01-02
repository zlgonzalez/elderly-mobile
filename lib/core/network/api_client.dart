import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import 'telemetry_http_client.dart';

/// Result of probing a candidate microservices base URL from the Settings panel.
class ConnectionTestResult {
  final bool isSuccess;
  final String normalizedUrl;
  final String message;
  final int? latencyMs;

  const ConnectionTestResult({
    required this.isSuccess,
    required this.normalizedUrl,
    required this.message,
    this.latencyMs,
  });
}

/// Holds mutable authentication/session state shared across [ApiClient]
/// instances within a session scope.
///
/// Defaults to [ApiSessionStore.shared] for backwards compatibility, while
/// allowing isolated instances in Riverpod overrides and unit tests.
class ApiSessionStore {
  static final ApiSessionStore shared = ApiSessionStore();

  String? authToken;
  String? refreshToken;
  String? institutionId;
  String? baseUrl;
  String? resolvedLocalBaseUrl;

  /// Monotonic session epoch incremented on every logout / token clear to
  /// prevent in-flight 401 refresh calls from resurrecting a logged-out session.
  int sessionEpoch = 0;
  int lastUnauthorizedEpoch = -1;

  Future<bool> Function()? refreshHandler;
  VoidCallback? unauthorizedHandler;
  Object? handlerOwner;
  Future<bool>? refreshInFlight;

  void clearSession() {
    sessionEpoch++;
    authToken = null;
    refreshToken = null;
    institutionId = null;
    resolvedLocalBaseUrl = null;
    refreshInFlight = null;
  }

  void configureAuthHandlers({
    Object? owner,
    Future<bool> Function()? onRefreshToken,
    VoidCallback? onUnauthorized,
  }) {
    handlerOwner = owner;
    refreshHandler = onRefreshToken;
    unauthorizedHandler = onUnauthorized;
  }

  void clearAuthHandlers({Object? owner}) {
    if (owner == null || identical(handlerOwner, owner)) {
      handlerOwner = null;
      refreshHandler = null;
      unauthorizedHandler = null;
    }
  }

  void reset() {
    clearSession();
    baseUrl = null;
    lastUnauthorizedEpoch = -1;
    clearAuthHandlers();
  }
}

/// Central HTTP Client for backend microservices.
/// Provides standardized authentication headers, JSON encoding/decoding,
/// epoch-guarded coalesced 401 token refresh, and typed error handling.
class ApiClient {
  final ApiSessionStore _session;
  final String baseUrl;
  String? _authToken;
  String? _refreshToken;
  String? _activeInstitutionId;
  final Duration requestTimeout;
  final http.Client? _httpClient;
  final bool _ownsHttpClient;
  final Future<bool> Function()? _onRefreshToken;
  final VoidCallback? _onUnauthorized;

  ApiClient({
    required this.baseUrl,
    ApiSessionStore? sessionStore,
    String? initialAuthToken,
    String? initialRefreshToken,
    String? initialInstitutionId,
    this.requestTimeout = const Duration(seconds: 4),
    http.Client? httpClient,
    Future<bool> Function()? onRefreshToken,
    VoidCallback? onUnauthorized,
  })  : _session = sessionStore ?? ApiSessionStore.shared,
        _httpClient = httpClient ?? TelemetryHttpClient(),
        _ownsHttpClient = httpClient == null,
        _onRefreshToken = onRefreshToken,
        _onUnauthorized = onUnauthorized {
    // FR-006: Clear shared auth tokens immediately if base URL changed.
    if (_session.baseUrl != null && _session.baseUrl != baseUrl) {
      _session.clearSession();
    }
    _session.baseUrl = baseUrl;
    _authToken = initialAuthToken ?? _session.authToken;
    _refreshToken = initialRefreshToken ?? _session.refreshToken;
    _activeInstitutionId = initialInstitutionId ?? _session.institutionId;
  }

  static String? get sharedAuthToken => ApiSessionStore.shared.authToken;
  static String? get sharedRefreshToken => ApiSessionStore.shared.refreshToken;
  static int get sessionEpoch => ApiSessionStore.shared.sessionEpoch;

  int get currentSessionEpoch => _session.sessionEpoch;

  /// Clears all shared auth tokens and institution state (e.g., on base URL change or logout).
  static void clearSharedSession() {
    ApiSessionStore.shared.clearSession();
  }

  /// Registers process-wide 401 refresh and unauthorized callbacks.
  static void configureAuthHandlers({
    Object? owner,
    Future<bool> Function()? onRefreshToken,
    VoidCallback? onUnauthorized,
  }) {
    ApiSessionStore.shared.configureAuthHandlers(
      owner: owner,
      onRefreshToken: onRefreshToken,
      onUnauthorized: onUnauthorized,
    );
  }

  /// Clears process-wide handlers only if owned by [owner].
  static void clearAuthHandlers({Object? owner}) {
    ApiSessionStore.shared.clearAuthHandlers(owner: owner);
  }

  @visibleForTesting
  static void resetForTesting() {
    ApiSessionStore.shared.reset();
  }

  void close() {
    if (_ownsHttpClient) {
      _httpClient?.close();
    }
  }

  String? get authToken => _authToken;
  String? get refreshToken => _refreshToken;
  String? get activeInstitutionId => _activeInstitutionId;

  String get _effectiveBaseUrl =>
      ((baseUrl == 'http://127.0.0.1:8080/api/v1' ||
                  baseUrl == 'http://10.0.2.2:8080/api/v1') &&
              _session.resolvedLocalBaseUrl != null)
          ? _session.resolvedLocalBaseUrl!
          : baseUrl;

  void setAuthToken(
    String token, {
    String? refreshToken,
    bool isNewSession = false,
  }) {
    if (isNewSession) {
      _session.sessionEpoch++;
      _session.refreshInFlight = null;
    }
    _authToken = token;
    _session.authToken = token;
    if (refreshToken != null) {
      _refreshToken = refreshToken;
      _session.refreshToken = refreshToken;
    } else if (isNewSession) {
      _refreshToken = null;
      _session.refreshToken = null;
    }
  }

  void setRefreshToken(String? refreshToken) {
    _refreshToken = refreshToken;
    _session.refreshToken = refreshToken;
  }

  void clearAuthToken() {
    _authToken = null;
    _refreshToken = null;
    _activeInstitutionId = null;
    _session.clearSession();
  }

  void setActiveInstitutionId(String? institutionId) {
    final normalized =
        (institutionId != null && institutionId.trim().isNotEmpty)
            ? institutionId.trim()
            : null;
    _activeInstitutionId = normalized;
    _session.institutionId = normalized;
  }

  Map<String, String> get _headers {
    // Keep instance token synced with shared rotated token across multi-instance clients.
    final effectiveToken = _session.authToken ?? _authToken;
    final effectiveInstitution = _session.institutionId ?? _activeInstitutionId;
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (effectiveToken != null && effectiveToken.isNotEmpty) {
      headers['Authorization'] = 'Bearer $effectiveToken';
    }
    if (effectiveInstitution != null && effectiveInstitution.isNotEmpty) {
      headers['X-Institution-ID'] = effectiveInstitution;
    }
    return headers;
  }

  String resolveMediaUrl(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) {
      return '';
    }
    if (pathOrUrl.startsWith('https://')) {
      return pathOrUrl;
    }
    if (pathOrUrl.startsWith('http://')) {
      if (kReleaseMode) {
        return pathOrUrl.replaceFirst('http://', 'https://');
      }
      return pathOrUrl;
    }
    if (pathOrUrl.startsWith('assets/')) {
      return pathOrUrl;
    }
    try {
      final baseUri = Uri.parse(_effectiveBaseUrl);
      final cleanPath = pathOrUrl.startsWith('/') ? pathOrUrl : '/$pathOrUrl';
      final scheme = kReleaseMode ? 'https' : baseUri.scheme;
      final portSuffix =
          (baseUri.hasPort && baseUri.port != 80 && baseUri.port != 443)
              ? ':${baseUri.port}'
              : '';
      return '$scheme://${baseUri.host}$portSuffix$cleanPath';
    } catch (_) {
      return pathOrUrl;
    }
  }

  Uri _buildUri(String endpoint,
      [Map<String, dynamic>? queryParameters, String? overrideBaseUrl]) {
    if (endpoint.contains('..')) {
      throw const ApiException(
        statusCode: 400,
        message: 'Invalid request path.',
      );
    }
    final targetBase = overrideBaseUrl ?? _effectiveBaseUrl;
    final cleanBase = targetBase.endsWith('/')
        ? targetBase.substring(0, targetBase.length - 1)
        : targetBase;
    final cleanEndpoint = endpoint.startsWith('/') ? endpoint : '/$endpoint';
    final fullUrl = '$cleanBase$cleanEndpoint';
    final uri = Uri.parse(fullUrl);
    if (uri.pathSegments.any((seg) => seg == '..')) {
      throw const ApiException(
        statusCode: 400,
        message: 'Invalid request path.',
      );
    }
    if (queryParameters != null && queryParameters.isNotEmpty) {
      final stringParams =
          queryParameters.map((k, v) => MapEntry(k, v.toString()));
      return uri.replace(queryParameters: {
        ...uri.queryParameters,
        ...stringParams,
      });
    }
    return uri;
  }

  bool _isAuthBypassEndpoint(String endpoint) {
    final normalized = endpoint.toLowerCase();
    return normalized.startsWith('/auth/login') ||
        normalized.startsWith('/auth/refresh') ||
        normalized.startsWith('/auth/logout') ||
        normalized.startsWith('/auth/onboarding');
  }

  /// Returns true when [pathOrUrl] targets the backend's protected media
  /// endpoint (`/api/v1/media/...`), either as a relative path or an absolute
  /// URL pointing at this client's configured API host.
  bool isProtectedMediaUrl(String? pathOrUrl) {
    return extractMediaEndpoint(pathOrUrl) != null;
  }

  /// Extracts the `/media/...` endpoint relative to `baseUrl` (which includes
  /// `/api/v1`) when [pathOrUrl] points to a protected backend media resource.
  /// Returns `null` for external third-party URLs or local assets.
  String? extractMediaEndpoint(String? pathOrUrl) {
    if (pathOrUrl == null || pathOrUrl.isEmpty) {
      return null;
    }
    final trimmed = pathOrUrl.trim();
    if (trimmed.startsWith('assets/')) {
      return null;
    }
    if (trimmed.startsWith('/api/v1/media/')) {
      return trimmed.substring('/api/v1'.length);
    }
    if (trimmed.startsWith('/media/')) {
      return trimmed;
    }
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      try {
        final uri = Uri.parse(trimmed);
        final baseUri = Uri.parse(_effectiveBaseUrl);
        final sameHost = uri.host.toLowerCase() == baseUri.host.toLowerCase();
        if (sameHost && uri.path.startsWith('/api/v1/media/')) {
          final endpoint = uri.path.substring('/api/v1'.length);
          return uri.hasQuery ? '$endpoint?${uri.query}' : endpoint;
        }
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  /// Coalesces concurrent 401 refresh attempts into a single in-flight refresh call,
  /// guarded by [_session.sessionEpoch] so a logout/clear cannot be resurrected.
  Future<bool> _attemptTokenRefresh() async {
    final handler = _onRefreshToken ?? _session.refreshHandler;
    if (handler == null) return false;

    final existingInFlight = _session.refreshInFlight;
    if (existingInFlight != null) {
      final refreshed = await existingInFlight;
      if (refreshed) {
        _authToken = _session.authToken ?? _authToken;
        _refreshToken = _session.refreshToken ?? _refreshToken;
      }
      return refreshed;
    }

    final epochAtStart = _session.sessionEpoch;
    final completer = Completer<bool>();
    final future = completer.future;
    _session.refreshInFlight = future;
    try {
      final refreshed = await handler();
      final stillSameSession = refreshed && epochAtStart == _session.sessionEpoch;
      if (stillSameSession) {
        _authToken = _session.authToken ?? _authToken;
        _refreshToken = _session.refreshToken ?? _refreshToken;
      }
      completer.complete(stillSameSession);
      return stillSameSession;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      if (identical(_session.refreshInFlight, future)) {
        _session.refreshInFlight = null;
      }
    }
  }

  void _triggerUnauthorized(int epochAtRequest) {
    // Only trigger unauthorized callback once per active session epoch.
    // Never wipe a newer session if this 401 belongs to a stale epoch.
    if (epochAtRequest != _session.sessionEpoch ||
        _session.lastUnauthorizedEpoch == epochAtRequest) {
      return;
    }
    _session.lastUnauthorizedEpoch = epochAtRequest;
    clearAuthToken();
    (_onUnauthorized ?? _session.unauthorizedHandler)?.call();
  }

  /// Tests reachability of a candidate base URL (or this client's `baseUrl`)
  /// by sending a GET request to `/auth/demo-accounts` within the request timeout.
  Future<ConnectionTestResult> testConnection(
    [String? candidateBaseUrl, bool? requireHttps]
  ) async {
    final rawTarget = candidateBaseUrl ?? baseUrl;
    final enforceHttps = requireHttps ?? !kDebugMode;
    final validationError = AppConfig.validateBaseUrl(
      rawTarget,
      requireHttps: enforceHttps,
    );
    if (validationError != null) {
      return ConnectionTestResult(
        isSuccess: false,
        normalizedUrl: rawTarget.trim(),
        message: validationError,
      );
    }

    final normalized = AppConfig.normalizeBaseUrl(rawTarget);
    final probeUri = Uri.parse('$normalized/auth/demo-accounts');
    final stopwatch = Stopwatch()..start();
    const probeHeaders = <String, String>{'Accept': 'application/json'};

    try {
      final response = _httpClient != null
          ? await _httpClient
              .get(probeUri, headers: probeHeaders)
              .timeout(requestTimeout)
          : await http
              .get(probeUri, headers: probeHeaders)
              .timeout(requestTimeout);
      stopwatch.stop();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return ConnectionTestResult(
          isSuccess: true,
          normalizedUrl: normalized,
          latencyMs: stopwatch.elapsedMilliseconds,
          message:
              'Connected to microservices gateway (${stopwatch.elapsedMilliseconds} ms)',
        );
      } else {
        return ConnectionTestResult(
          isSuccess: false,
          normalizedUrl: normalized,
          latencyMs: stopwatch.elapsedMilliseconds,
          message:
              'Server responded with HTTP ${response.statusCode} at $normalized',
        );
      }
    } catch (e) {
      stopwatch.stop();
      return ConnectionTestResult(
        isSuccess: false,
        normalizedUrl: normalized,
        message:
            'Unable to reach server at $normalized. Verify both devices are on the same Wi-Fi and microservices are running.',
      );
    }
  }

  Future<http.Response> _executeRawWithAuthRetry({
    required String method,
    required String endpoint,
    required Future<http.Response> Function(Map<String, String> headers) send,
    required Duration timeout,
  }) async {
    final uri = _buildUri(endpoint);
    final epochAtRequest = _session.sessionEpoch;
    final sentToken = _session.authToken ?? _authToken;
    try {
      final response = await send(_headers).timeout(timeout);
      if (response.statusCode == 401 && !_isAuthBypassEndpoint(endpoint)) {
        // Stale-epoch 401: session already changed while this request was in flight.
        // Never refresh or replay User A's request under User B's credentials.
        if (epochAtRequest != _session.sessionEpoch) {
          throw const ApiException(
            statusCode: 401,
            message: 'Session changed while request was in flight.',
          );
        }

        // If another request already rotated the token while this one was in flight,
        // retry directly with the rotated token instead of triggering a duplicate refresh.
        if (_session.authToken != null &&
            _session.authToken != sentToken &&
            epochAtRequest == _session.sessionEpoch) {
          _authToken = _session.authToken;
          final retryResponse = await send(_headers).timeout(timeout);
          if (retryResponse.statusCode == 401) {
            _triggerUnauthorized(epochAtRequest);
          }
          return retryResponse;
        }

        final refreshed = await _attemptTokenRefresh();
        if (epochAtRequest != _session.sessionEpoch) {
          throw const ApiException(
            statusCode: 401,
            message: 'Session changed while request was in flight.',
          );
        }
        if (refreshed) {
          final retryResponse = await send(_headers).timeout(timeout);
          if (retryResponse.statusCode == 401) {
            _triggerUnauthorized(epochAtRequest);
          }
          return retryResponse;
        } else {
          _triggerUnauthorized(epochAtRequest);
        }
      }
      return response;
    } on ApiException {
      rethrow;
    } on TimeoutException catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiClient] $method $uri timed out: $e');
      }
      throw ApiException(
        statusCode: 0,
        message: 'Request timed out. Please check your connection and try again.',
        isNetworkError: true,
        isTimeout: true,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[ApiClient] $method $uri failed: $e');
      }
      throw ApiException(
        statusCode: 0,
        message: 'Unable to reach server. Please check your connection and try again.',
        isNetworkError: true,
      );
    }
  }

  Future<dynamic> _executeWithAuthRetry({
    required String method,
    required String endpoint,
    required Future<http.Response> Function(Map<String, String> headers) send,
    required Duration timeout,
  }) async {
    final response = await _executeRawWithAuthRetry(
      method: method,
      endpoint: endpoint,
      send: send,
      timeout: timeout,
    );
    return _handleResponse(response);
  }

  /// Performs an authenticated GET request returning the raw [http.Response]
  /// (used for media endpoints that return either presigned JSON or image bytes).
  Future<http.Response> getRaw(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    Map<String, String>? extraHeaders,
    Duration? timeout,
  }) async {
    final uri = _buildUri(endpoint, queryParameters);
    final effectiveTimeout = timeout ?? requestTimeout;
    if (kDebugMode) {
      debugPrint(
          '[ApiClient] GET(raw) $uri (token: ${(_session.authToken ?? _authToken) != null ? "yes" : "no"})');
    }
    final response = await _executeRawWithAuthRetry(
      method: 'GET',
      endpoint: endpoint,
      timeout: effectiveTimeout,
      send: (headers) {
        final merged = extraHeaders == null || extraHeaders.isEmpty
            ? headers
            : {...headers, ...extraHeaders};
        return _httpClient != null
            ? _httpClient.get(uri, headers: merged)
            : http.get(uri, headers: merged);
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      // Reuse standardized error parsing for non-2xx responses.
      _handleResponse(response);
    }
    return response;
  }

  Future<dynamic> get(String endpoint,
      {Map<String, dynamic>? queryParameters}) async {
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint(
          '[ApiClient] GET $uri (token: ${(_session.authToken ?? _authToken) != null ? "yes" : "no"})');
    }
    return _executeWithAuthRetry(
      method: 'GET',
      endpoint: endpoint,
      timeout: requestTimeout,
      send: (headers) => _httpClient != null
          ? _httpClient.get(uri, headers: headers)
          : http.get(uri, headers: headers),
    );
  }

  Future<dynamic> post(String endpoint,
      {dynamic body,
      Map<String, dynamic>? queryParameters,
      Map<String, String>? extraHeaders,
      Duration? timeout}) async {
    final effectiveTimeout = timeout ?? requestTimeout;
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint('[ApiClient] POST $uri');
    }
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _executeWithAuthRetry(
      method: 'POST',
      endpoint: endpoint,
      timeout: effectiveTimeout,
      send: (headers) {
        final merged = extraHeaders == null || extraHeaders.isEmpty
            ? headers
            : {...headers, ...extraHeaders};
        return _httpClient != null
            ? _httpClient.post(uri, headers: merged, body: encodedBody)
            : http.post(uri, headers: merged, body: encodedBody);
      },
    );
  }

  Future<dynamic> patch(String endpoint,
      {dynamic body, Map<String, dynamic>? queryParameters}) async {
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint('[ApiClient] PATCH $uri');
    }
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _executeWithAuthRetry(
      method: 'PATCH',
      endpoint: endpoint,
      timeout: requestTimeout,
      send: (headers) => _httpClient != null
          ? _httpClient.patch(uri, headers: headers, body: encodedBody)
          : http.patch(uri, headers: headers, body: encodedBody),
    );
  }

  Future<dynamic> put(String endpoint,
      {dynamic body, Map<String, dynamic>? queryParameters}) async {
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint('[ApiClient] PUT $uri');
    }
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _executeWithAuthRetry(
      method: 'PUT',
      endpoint: endpoint,
      timeout: requestTimeout,
      send: (headers) => _httpClient != null
          ? _httpClient.put(uri, headers: headers, body: encodedBody)
          : http.put(uri, headers: headers, body: encodedBody),
    );
  }

  Future<dynamic> delete(String endpoint,
      {dynamic body, Map<String, dynamic>? queryParameters}) async {
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint('[ApiClient] DELETE $uri');
    }
    final encodedBody = body != null ? jsonEncode(body) : null;
    return _executeWithAuthRetry(
      method: 'DELETE',
      endpoint: endpoint,
      timeout: requestTimeout,
      send: (headers) => _httpClient != null
          ? _httpClient.delete(uri, headers: headers, body: encodedBody)
          : http.delete(uri, headers: headers, body: encodedBody),
    );
  }

  dynamic _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isNotEmpty) {
        return jsonDecode(response.body);
      }
      return null;
    } else {
      String message = 'HTTP ${response.statusCode}';
      Map<String, dynamic>? decodedBody;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          decodedBody = decoded;
          message = decoded['error']?.toString() ??
              decoded['message']?.toString() ??
              response.body;
        }
      } catch (_) {
        message = response.body.isNotEmpty
            ? response.body
            : 'HTTP ${response.statusCode}';
      }
      int? retryAfter;
      final headerRetry = response.headers['retry-after'];
      if (headerRetry != null) {
        retryAfter = int.tryParse(headerRetry.trim());
      }
      retryAfter ??= (decodedBody?['retry_after_seconds'] as num?)?.toInt();

      throw ApiException(
        statusCode: response.statusCode,
        message: message,
        body: decodedBody,
        retryAfterSeconds: retryAfter,
      );
    }
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final Map<String, dynamic>? body;
  final int? retryAfterSeconds;
  final bool isNetworkError;
  final bool isTimeout;

  const ApiException({
    required this.statusCode,
    required this.message,
    this.body,
    this.retryAfterSeconds,
    this.isNetworkError = false,
    this.isTimeout = false,
  });

  String? get code => body?['code']?.toString();

  Map<String, String> get fields {
    final raw = body?['fields'];
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return const {};
  }

  @override
  String toString() => 'ApiException: $statusCode ($message)';
}

/// Riverpod provider for the active [ApiSessionStore].
/// Defaults to [ApiSessionStore.shared] for backwards compatibility and can be
/// overridden with an isolated `ApiSessionStore()` per container in tests.
final apiSessionStoreProvider = Provider<ApiSessionStore>((ref) {
  return ApiSessionStore.shared;
});

/// Riverpod provider for ApiClient configured with AppConfig.apiBaseUrl
final apiClientProvider = Provider<ApiClient>((ref) {
  final apiBaseUrl = ref.watch(appConfigProvider.select((c) => c.apiBaseUrl));
  final sessionStore = ref.watch(apiSessionStoreProvider);
  final client = ApiClient(baseUrl: apiBaseUrl, sessionStore: sessionStore);
  ref.onDispose(client.close);
  return client;
});
