import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

/// Represents a resolved media source ready for Flutter image rendering.
class ResolvedMediaSource {
  final String? networkUrl;
  final Uint8List? bytes;
  final DateTime? expiresAt;

  const ResolvedMediaSource._({
    this.networkUrl,
    this.bytes,
    this.expiresAt,
  });

  const ResolvedMediaSource.network(String url, {DateTime? expiresAt})
      : this._(networkUrl: url, expiresAt: expiresAt);

  const ResolvedMediaSource.bytes(Uint8List data) : this._(bytes: data);

  bool get isNetwork => networkUrl != null && networkUrl!.isNotEmpty;
  bool get isBytes => bytes != null && bytes!.isNotEmpty;
}

class _CachedPresignedEntry {
  final String url;
  final DateTime expiresAt;
  final int sessionEpoch;

  const _CachedPresignedEntry({
    required this.url,
    required this.expiresAt,
    required this.sessionEpoch,
  });
}

/// Resolves private backend media endpoints (`/api/v1/media/...`) via
/// authenticated [ApiClient] requests.
///
/// Supports both:
/// 1. Production R2 presigned JSON contract (`Content-Type: application/json`,
///    `{"url": "<presigned-r2-url>", "expires_at": "<RFC3339>"}`), cached in
///    memory per session epoch until [expiryBuffer] before `expires_at`.
/// 2. Local development direct-bytes fallback (`Content-Type: image/*`).
class AuthenticatedMediaService {
  static const Duration defaultFallbackTtl = Duration(minutes: 4);
  static const Duration defaultExpiryBuffer = Duration(seconds: 30);
  static const int maxCacheEntries = 128;

  final ApiClient _apiClient;
  final Duration _expiryBuffer;
  final DateTime Function() _now;

  final Map<String, _CachedPresignedEntry> _cache = {};
  final Map<String, Future<ResolvedMediaSource>> _inFlight = {};

  AuthenticatedMediaService(
    this._apiClient, {
    Duration expiryBuffer = defaultExpiryBuffer,
    DateTime Function()? now,
  })  : _expiryBuffer = expiryBuffer,
        _now = now ?? DateTime.now;

  /// Resolves [rawUrl] into a renderable [ResolvedMediaSource].
  ///
  /// Non-API external `http(s)://` URLs are returned directly without calling
  /// [ApiClient]. Protected `/api/v1/media/...` URLs are fetched with Bearer
  /// auth and cached when returned as presigned R2 URLs.
  Future<ResolvedMediaSource> resolve(String rawUrl) async {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const ApiException(
        statusCode: 400,
        message: 'Empty media URL.',
      );
    }

    final endpoint = _apiClient.extractMediaEndpoint(trimmed);
    if (endpoint == null) {
      return ResolvedMediaSource.network(_apiClient.resolveMediaUrl(trimmed));
    }

    final currentEpoch = _apiClient.currentSessionEpoch;
    final cached = _lookupValidCache(endpoint, currentEpoch);
    if (cached != null) {
      return ResolvedMediaSource.network(
        cached.url,
        expiresAt: cached.expiresAt,
      );
    }

    final inFlightKey = '$currentEpoch::$endpoint';
    final existing = _inFlight[inFlightKey];
    if (existing != null) {
      return existing;
    }

    final future = _fetchAndCache(endpoint, currentEpoch);
    _inFlight[inFlightKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[inFlightKey], future)) {
        _inFlight.remove(inFlightKey);
      }
    }
  }

  _CachedPresignedEntry? _lookupValidCache(String endpoint, int currentEpoch) {
    final entry = _cache[endpoint];
    if (entry == null) return null;
    if (entry.sessionEpoch != currentEpoch) {
      _cache.remove(endpoint);
      return null;
    }
    final cutoff = entry.expiresAt.subtract(_expiryBuffer);
    if (!_now().isBefore(cutoff)) {
      _cache.remove(endpoint);
      return null;
    }
    return entry;
  }

  Future<ResolvedMediaSource> _fetchAndCache(
    String endpoint,
    int epochAtRequest,
  ) async {
    final response = await _apiClient.getRaw(
      endpoint,
      extraHeaders: const {'Accept': 'application/json, image/*'},
    );

    final contentType = (response.headers['content-type'] ?? '').toLowerCase();
    if (contentType.contains('application/json')) {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const ApiException(
          statusCode: 500,
          message: 'Invalid presigned media response.',
        );
      }
      final presignedUrl = decoded['url']?.toString().trim() ?? '';
      if (presignedUrl.isEmpty) {
        throw const ApiException(
          statusCode: 500,
          message: 'Missing presigned media URL.',
        );
      }
      final parsedExpiry = decoded['expires_at'] != null
          ? DateTime.tryParse(decoded['expires_at'].toString())?.toLocal()
          : null;
      final expiresAt = parsedExpiry ?? _now().add(defaultFallbackTtl);

      // Only cache if session epoch did not change while request was in flight.
      if (_apiClient.currentSessionEpoch == epochAtRequest) {
        if (_cache.length >= maxCacheEntries && !_cache.containsKey(endpoint)) {
          _cache.remove(_cache.keys.first);
        }
        _cache[endpoint] = _CachedPresignedEntry(
          url: presignedUrl,
          expiresAt: expiresAt,
          sessionEpoch: epochAtRequest,
        );
      }
      return ResolvedMediaSource.network(presignedUrl, expiresAt: expiresAt);
    }

    if (response.bodyBytes.isNotEmpty) {
      return ResolvedMediaSource.bytes(response.bodyBytes);
    }

    throw const ApiException(
      statusCode: 500,
      message: 'Empty media response body.',
    );
  }

  void clearCache() {
    _cache.clear();
  }
}

final authenticatedMediaServiceProvider =
    Provider<AuthenticatedMediaService>((ref) {
  final apiClient = ref.watch(apiClientProvider);
  final service = AuthenticatedMediaService(apiClient);
  ref.onDispose(service.clearCache);
  return service;
});
