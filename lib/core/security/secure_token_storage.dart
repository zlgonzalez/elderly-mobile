import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Persisted authentication tokens and minimal session metadata stored
/// in OS hardware-backed secure storage (iOS Keychain / Android Keystore).
class AuthSessionTokens {
  final String accessToken;
  final String? refreshToken;
  final String? institutionId;
  final String? userProfileJson;
  final int lastActivityEpochMs;

  const AuthSessionTokens({
    required this.accessToken,
    this.refreshToken,
    this.institutionId,
    this.userProfileJson,
    required this.lastActivityEpochMs,
  });

  AuthSessionTokens copyWith({
    String? accessToken,
    String? refreshToken,
    bool clearRefreshToken = false,
    String? institutionId,
    bool clearInstitutionId = false,
    String? userProfileJson,
    int? lastActivityEpochMs,
  }) {
    return AuthSessionTokens(
      accessToken: accessToken ?? this.accessToken,
      refreshToken:
          clearRefreshToken ? null : (refreshToken ?? this.refreshToken),
      institutionId:
          clearInstitutionId ? null : (institutionId ?? this.institutionId),
      userProfileJson: userProfileJson ?? this.userProfileJson,
      lastActivityEpochMs: lastActivityEpochMs ?? this.lastActivityEpochMs,
    );
  }

  Map<String, dynamic> toJson() => {
        'accessToken': accessToken,
        if (refreshToken != null) 'refreshToken': refreshToken,
        if (institutionId != null) 'institutionId': institutionId,
        if (userProfileJson != null) 'userProfileJson': userProfileJson,
        'lastActivityEpochMs': lastActivityEpochMs,
      };

  factory AuthSessionTokens.fromJson(Map<String, dynamic> json) {
    return AuthSessionTokens(
      accessToken: json['accessToken']?.toString() ?? '',
      refreshToken: json['refreshToken']?.toString(),
      institutionId: json['institutionId']?.toString(),
      userProfileJson: json['userProfileJson']?.toString(),
      // Fail closed (0) when lastActivityEpochMs is missing so corrupted/tampered
      // entries never bypass cold-start inactivity timeout checks.
      lastActivityEpochMs: (json['lastActivityEpochMs'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Abstract secure token storage contract for testability and platform isolation.
abstract class SecureTokenStorage {
  Future<AuthSessionTokens?> readSession();
  Future<void> saveSession(AuthSessionTokens session);
  Future<void> updateTokens({
    required String accessToken,
    String? refreshToken,
  });
  Future<void> updateLastActivity(DateTime timestamp);
  Future<void> clearSession();
}

/// Hardware-backed Keychain (iOS) / Keystore-backed EncryptedSharedPreferences (Android) storage.
/// Serializes all mutations to prevent read-modify-write races with `clearSession()`.
class FlutterSecureTokenStorage implements SecureTokenStorage {
  static const String _sessionKey = 'kubo_care_auth_session_v1';

  final FlutterSecureStorage _storage;
  Future<void> _writeChain = Future<void>.value();

  FlutterSecureTokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(
                encryptedSharedPreferences: true,
              ),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.unlocked_this_device,
              ),
            );

  Future<T> _synchronized<T>(Future<T> Function() action) {
    final next = _writeChain.then((_) => action());
    _writeChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<AuthSessionTokens?> _readSessionUnlocked() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final session = AuthSessionTokens.fromJson(decoded);
        if (session.accessToken.isEmpty) return null;
        return session;
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SecureTokenStorage] Failed to read session: $e');
      }
    }
    return null;
  }

  Future<void> _writeSessionUnlocked(AuthSessionTokens session) async {
    try {
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode(session.toJson()),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SecureTokenStorage] Failed to save session: $e');
      }
    }
  }

  @override
  Future<AuthSessionTokens?> readSession() =>
      _synchronized(_readSessionUnlocked);

  @override
  Future<void> saveSession(AuthSessionTokens session) =>
      _synchronized(() => _writeSessionUnlocked(session));

  @override
  Future<void> updateTokens({
    required String accessToken,
    String? refreshToken,
  }) =>
      _synchronized(() async {
        final existing = await _readSessionUnlocked();
        // Never resurrect a session that was already cleared by logout/timeout.
        if (existing == null) return;
        await _writeSessionUnlocked(
          existing.copyWith(
            accessToken: accessToken,
            refreshToken: refreshToken ?? existing.refreshToken,
            lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      });

  @override
  Future<void> updateLastActivity(DateTime timestamp) =>
      _synchronized(() async {
        final existing = await _readSessionUnlocked();
        if (existing == null) return;
        await _writeSessionUnlocked(
          existing.copyWith(
              lastActivityEpochMs: timestamp.millisecondsSinceEpoch),
        );
      });

  @override
  Future<void> clearSession() => _synchronized(() async {
        try {
          await _storage.delete(key: _sessionKey);
        } catch (e) {
          if (kDebugMode) {
            debugPrint(
                '[SecureTokenStorage] Failed to delete session key, attempting deleteAll: $e');
          }
          try {
            await _storage.deleteAll();
          } catch (deleteAllError) {
            if (kDebugMode) {
              debugPrint(
                  '[SecureTokenStorage] deleteAll failed, overwriting key with empty sentinel: $deleteAllError');
            }
            try {
              await _storage.write(key: _sessionKey, value: '');
            } catch (_) {}
          }
        }
      });
}

/// Deterministic in-memory implementation for unit and widget tests.
class InMemorySecureTokenStorage implements SecureTokenStorage {
  AuthSessionTokens? _session;

  @override
  Future<AuthSessionTokens?> readSession() async => _session;

  @override
  Future<void> saveSession(AuthSessionTokens session) async {
    _session = session;
  }

  @override
  Future<void> updateTokens({
    required String accessToken,
    String? refreshToken,
  }) async {
    final existing = _session;
    // Never resurrect a cleared session.
    if (existing == null) return;
    _session = existing.copyWith(
      accessToken: accessToken,
      refreshToken: refreshToken ?? existing.refreshToken,
      lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> updateLastActivity(DateTime timestamp) async {
    final existing = _session;
    if (existing == null) return;
    _session = existing.copyWith(
      lastActivityEpochMs: timestamp.millisecondsSinceEpoch,
    );
  }

  @override
  Future<void> clearSession() async {
    _session = null;
  }
}

final secureTokenStorageProvider = Provider<SecureTokenStorage>((ref) {
  return FlutterSecureTokenStorage();
});
