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

/// Central HTTP Client for backend microservices.
/// Provides standardized authentication headers, JSON encoding/decoding,
/// epoch-guarded coalesced 401 token refresh, and typed error handling.
class ApiClient {
  static String? _sharedAuthToken;
  static String? _sharedRefreshToken;
  static String? _sharedInstitutionId;
  static String? _sharedBaseUrl;
  static String? _resolvedLocalBaseUrl;

  /// Monotonic session epoch incremented on every logout / token clear to
  /// prevent in-flight 401 refresh calls from resurrecting a logged-out session.
  static int _sessionEpoch = 0;
  static int _lastUnauthorizedEpoch = -1;

  /// Optional hooks registered by AuthNotifier for 401 handling.
  static Future<bool> Function()? _sharedRefreshHandler;
  static VoidCallback? _sharedUnauthorizedHandler;
  static Object? _sharedHandlerOwner;
  static Future<bool>? _refreshInFlight;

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
    String? initialAuthToken,
    String? initialRefreshToken,
    String? initialInstitutionId,
    this.requestTimeout = const Duration(seconds: 4),
    http.Client? httpClient,
    Future<bool> Function()? onRefreshToken,
    VoidCallback? onUnauthorized,
  })  : _httpClient = httpClient ?? TelemetryHttpClient(),
        _ownsHttpClient = httpClient == null,
        _onRefreshToken = onRefreshToken,
        _onUnauthorized = onUnauthorized {
    // FR-006: Clear shared auth tokens immediately if base URL changed.
    if (_sharedBaseUrl != null && _sharedBaseUrl != baseUrl) {
      clearSharedSession();
    }
    _sharedBaseUrl = baseUrl;
    _authToken = initialAuthToken ?? _sharedAuthToken;
    _refreshToken = initialRefreshToken ?? _sharedRefreshToken;
    _activeInstitutionId = initialInstitutionId ?? _sharedInstitutionId;
  }

  static String? get sharedAuthToken => _sharedAuthToken;
  static String? get sharedRefreshToken => _sharedRefreshToken;
  static int get sessionEpoch => _sessionEpoch;

  /// Clears all shared auth tokens and institution state (e.g., on base URL change or logout).
  static void clearSharedSession() {
    _sessionEpoch++;
    _sharedAuthToken = null;
    _sharedRefreshToken = null;
    _sharedInstitutionId = null;
    _resolvedLocalBaseUrl = null;
    _refreshInFlight = null;
  }

  /// Registers process-wide 401 refresh and unauthorized callbacks.
  static void configureAuthHandlers({
    Object? owner,
    Future<bool> Function()? onRefreshToken,
    VoidCallback? onUnauthorized,
  }) {
    _sharedHandlerOwner = owner;
    _sharedRefreshHandler = onRefreshToken;
    _sharedUnauthorizedHandler = onUnauthorized;
  }

  /// Clears process-wide handlers only if owned by [owner].
  static void clearAuthHandlers({Object? owner}) {
    if (owner == null || identical(_sharedHandlerOwner, owner)) {
      _sharedHandlerOwner = null;
      _sharedRefreshHandler = null;
      _sharedUnauthorizedHandler = null;
    }
  }

  @visibleForTesting
  static void resetForTesting() {
    clearSharedSession();
    _sharedBaseUrl = null;
    _lastUnauthorizedEpoch = -1;
    clearAuthHandlers();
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
              _resolvedLocalBaseUrl != null)
          ? _resolvedLocalBaseUrl!
          : baseUrl;

  void setAuthToken(
    String token, {
    String? refreshToken,
    bool isNewSession = false,
  }) {
    if (isNewSession) {
      _sessionEpoch++;
      _refreshInFlight = null;
    }
    _authToken = token;
    _sharedAuthToken = token;
    if (refreshToken != null) {
      _refreshToken = refreshToken;
      _sharedRefreshToken = refreshToken;
    } else if (isNewSession) {
      _refreshToken = null;
      _sharedRefreshToken = null;
    }
  }

  void setRefreshToken(String? refreshToken) {
    _refreshToken = refreshToken;
    _sharedRefreshToken = refreshToken;
  }

  void clearAuthToken() {
    _sessionEpoch++;
    _authToken = null;
    _refreshToken = null;
    _activeInstitutionId = null;
    _sharedAuthToken = null;
    _sharedRefreshToken = null;
    _sharedInstitutionId = null;
    _refreshInFlight = null;
  }

  void setActiveInstitutionId(String? institutionId) {
    final normalized =
        (institutionId != null && institutionId.trim().isNotEmpty)
            ? institutionId.trim()
            : null;
    _activeInstitutionId = normalized;
    _sharedInstitutionId = normalized;
  }

  Map<String, String> get _headers {
    // Keep instance token synced with shared rotated token across multi-instance clients.
    final effectiveToken = _sharedAuthToken ?? _authToken;
    final effectiveInstitution = _sharedInstitutionId ?? _activeInstitutionId;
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

  /// Coalesces concurrent 401 refresh attempts into a single in-flight refresh call,
  /// guarded by [_sessionEpoch] so a logout/clear cannot be resurrected.
  Future<bool> _attemptTokenRefresh() async {
    final handler = _onRefreshToken ?? _sharedRefreshHandler;
    if (handler == null) return false;

    final existingInFlight = _refreshInFlight;
    if (existingInFlight != null) {
      final refreshed = await existingInFlight;
      if (refreshed) {
        _authToken = _sharedAuthToken ?? _authToken;
        _refreshToken = _sharedRefreshToken ?? _refreshToken;
      }
      return refreshed;
    }

    final epochAtStart = _sessionEpoch;
    final completer = Completer<bool>();
    final future = completer.future;
    _refreshInFlight = future;
    try {
      final refreshed = await handler();
      final stillSameSession = refreshed && epochAtStart == _sessionEpoch;
      if (stillSameSession) {
        _authToken = _sharedAuthToken ?? _authToken;
        _refreshToken = _sharedRefreshToken ?? _refreshToken;
      }
      completer.complete(stillSameSession);
      return stillSameSession;
    } catch (_) {
      completer.complete(false);
      return false;
    } finally {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
    }
  }

  void _triggerUnauthorized(int epochAtRequest) {
    // Only trigger unauthorized callback once per active session epoch.
    // Never wipe a newer session if this 401 belongs to a stale epoch.
    if (epochAtRequest != _sessionEpoch ||
        _lastUnauthorizedEpoch == epochAtRequest) {
      return;
    }
    _lastUnauthorizedEpoch = epochAtRequest;
    clearAuthToken();
    (_onUnauthorized ?? _sharedUnauthorizedHandler)?.call();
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

  Future<dynamic> _executeWithAuthRetry({
    required String method,
    required String endpoint,
    required Future<http.Response> Function(Map<String, String> headers) send,
    required Duration timeout,
  }) async {
    final uri = _buildUri(endpoint);
    final epochAtRequest = _sessionEpoch;
    final sentToken = _sharedAuthToken ?? _authToken;
    try {
      final response = await send(_headers).timeout(timeout);
      if (response.statusCode == 401 && !_isAuthBypassEndpoint(endpoint)) {
        // Stale-epoch 401: session already changed while this request was in flight.
        // Never refresh or replay User A's request under User B's credentials.
        if (epochAtRequest != _sessionEpoch) {
          throw const ApiException(
            statusCode: 401,
            message: 'Session changed while request was in flight.',
          );
        }

        // If another request already rotated the token while this one was in flight,
        // retry directly with the rotated token instead of triggering a duplicate refresh.
        if (_sharedAuthToken != null &&
            _sharedAuthToken != sentToken &&
            epochAtRequest == _sessionEpoch) {
          _authToken = _sharedAuthToken;
          final retryResponse = await send(_headers).timeout(timeout);
          if (retryResponse.statusCode == 401) {
            _triggerUnauthorized(epochAtRequest);
          }
          return _handleResponse(retryResponse);
        }

        final refreshed = await _attemptTokenRefresh();
        if (epochAtRequest != _sessionEpoch) {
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
          return _handleResponse(retryResponse);
        } else {
          _triggerUnauthorized(epochAtRequest);
        }
      }
      return _handleResponse(response);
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

  Future<dynamic> get(String endpoint,
      {Map<String, dynamic>? queryParameters}) async {
    final uri = _buildUri(endpoint, queryParameters);
    if (kDebugMode) {
      debugPrint(
          '[ApiClient] GET $uri (token: ${(_sharedAuthToken ?? _authToken) != null ? "yes" : "no"})');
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

/// Riverpod provider for ApiClient configured with AppConfig.apiBaseUrl
final apiClientProvider = Provider<ApiClient>((ref) {
  final apiBaseUrl = ref.watch(appConfigProvider.select((c) => c.apiBaseUrl));
  final client = ApiClient(baseUrl: apiBaseUrl);
  ref.onDispose(client.close);
  return client;
});
