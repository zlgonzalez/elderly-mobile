import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../core/network/api_client.dart';
import '../../core/security/secure_token_storage.dart';
import '../../domain/entities/user_profile.dart';
import 'auth_repository.dart';

class HttpAuthRepository implements AuthRepository {
  final ApiClient _apiClient;
  final SecureTokenStorage _tokenStorage;
  UserProfile? _currentUser;
  List<DemoAccount>? _cachedDemoAccounts;

  HttpAuthRepository({
    required ApiClient apiClient,
    SecureTokenStorage? tokenStorage,
  })  : _apiClient = apiClient,
        _tokenStorage = tokenStorage ?? InMemorySecureTokenStorage();

  bool _isAuthError(Object error) =>
      error is ApiException &&
      (error.statusCode == 401 || error.statusCode == 403);

  String? _extractRefreshToken(Map<String, dynamic> res) {
    final raw = res['refresh_token'] ?? res['refreshToken'];
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  String? _extractAccessToken(Map<String, dynamic> res) {
    final raw = res['token'] ?? res['access_token'] ?? res['accessToken'];
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  String? _extractInstitutionId(
    Map<String, dynamic> res,
    Map<String, dynamic> userData,
  ) {
    final raw = userData['institution_id'] ??
        userData['institutionId'] ??
        res['institution_id'] ??
        res['institutionId'];
    if (raw is String && raw.trim().isNotEmpty) {
      return raw.trim();
    }
    return null;
  }

  Future<void> _persistSession({
    required String accessToken,
    String? refreshToken,
    String? institutionId,
    required UserProfile user,
  }) async {
    _apiClient.setAuthToken(
      accessToken,
      refreshToken: refreshToken,
      isNewSession: true,
    );
    // Always sync active institution ID (clearing prior user's tenant when null/empty).
    _apiClient.setActiveInstitutionId(institutionId);
    _currentUser = user;
    await _tokenStorage.saveSession(
      AuthSessionTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
        institutionId: institutionId,
        userProfileJson: jsonEncode(user.toJson()),
        lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }

  bool _isJwtExpired(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final normalized = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(normalized)));
      if (payload is Map<String, dynamic>) {
        final exp = payload['exp'];
        if (exp is num) {
          final expMs = exp.toInt() * 1000;
          return DateTime.now().millisecondsSinceEpoch >= expMs;
        }
      }
    } catch (_) {
      // Non-standard or opaque token; leave server to validate.
    }
    return false;
  }

  @override
  Future<List<DemoAccount>> getDemoAccounts() async {
    if (!kDebugMode) {
      throw const ApiException(
        statusCode: 403,
        message: 'Demo accounts are disabled in release builds.',
      );
    }
    final res = await _apiClient.get('/auth/demo-accounts');
    if (res is List) {
      final accounts = res.map((item) {
        final acc = DemoAccount.fromJson(item as Map<String, dynamic>);
        return DemoAccount(
          id: acc.id,
          email: acc.email,
          username: acc.username,
          password: acc.password,
          fullName: acc.fullName,
          role: acc.role,
          relation: acc.relation,
          phone: acc.phone,
          linkedResidentId: acc.linkedResidentId,
          residentName: acc.residentName,
          residentAge: acc.residentAge,
          avatarUrl: _apiClient.resolveMediaUrl(acc.avatarUrl),
          tag: acc.tag,
        );
      }).toList();
      _cachedDemoAccounts = accounts;
      return accounts;
    }
    return const [];
  }

  @override
  Future<UserProfile?> loginWithCredentials(
    String username,
    String password,
  ) async {
    final cleanUsername = username.trim();

    try {
      final res = await _apiClient.post(
        '/auth/login',
        body: {
          'username': cleanUsername,
          'email': cleanUsername,
          'password': password,
        },
      );

      if (res is Map<String, dynamic>) {
        final token = _extractAccessToken(res);
        if (token == null) {
          return null;
        }
        final refreshToken = _extractRefreshToken(res);
        final userData = res['user'] as Map<String, dynamic>? ?? {};
        final institutionId = _extractInstitutionId(res, userData);

        final roleStr = userData['role'] as String? ?? 'family';
        final userRole = roleStr.toLowerCase() == 'admin'
            ? UserRole.admin
            : roleStr.toLowerCase() == 'caregiver'
                ? UserRole.visitingCaregiver
                : UserRole.familyMember;

        final linkedResidentId =
            userData['linked_resident_id']?.toString() ??
                userData['linkedResidentId']?.toString() ??
                '';

        final user = UserProfile(
          id: userData['id']?.toString() ??
              'user_${DateTime.now().millisecondsSinceEpoch}',
          username: userData['username']?.toString().isNotEmpty == true
              ? userData['username'].toString()
              : cleanUsername,
          fullName: userData['name']?.toString() ?? cleanUsername,
          role: userRole,
          relation: userRole == UserRole.admin
              ? 'Administrator'
              : userRole == UserRole.visitingCaregiver
                  ? 'Caregiver'
                  : 'Family Member',
          phone: userData['phone_number']?.toString() ?? '',
          linkedResidentId: linkedResidentId,
        );

        await _persistSession(
          accessToken: token,
          refreshToken: refreshToken,
          institutionId: institutionId,
          user: user,
        );
        return user;
      }
      return null;
    } catch (e) {
      if (_isAuthError(e)) {
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<CaregiverSignUpInitiationResult> initiateCaregiverSignUp(
      String email) async {
    final res = await _apiClient.post(
      '/auth/onboarding/initiate',
      body: {'email': email.trim()},
    );
    if (res is Map<String, dynamic>) {
      return CaregiverSignUpInitiationResult.fromJson(res);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response from onboarding service',
    );
  }

  @override
  Future<CaregiverSignUpInitiationResult> resendCaregiverSignUpCode(
      String email) async {
    final res = await _apiClient.post(
      '/auth/onboarding/resend',
      body: {'email': email.trim()},
    );
    if (res is Map<String, dynamic>) {
      return CaregiverSignUpInitiationResult.fromJson(res);
    }
    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response from onboarding service',
    );
  }

  @override
  Future<UserProfile> finalizeCaregiverSignUp({
    required String email,
    required String code,
    required String username,
    required String password,
  }) async {
    final res = await _apiClient.post(
      '/auth/onboarding/finalize',
      body: {
        'email': email.trim(),
        'code': code.trim(),
        'username': username.trim(),
        'password': password,
      },
    );

    if (res is Map<String, dynamic>) {
      final token = _extractAccessToken(res);
      if (token != null) {
        final refreshToken = _extractRefreshToken(res);
        final userData = res['user'] as Map<String, dynamic>? ?? {};
        final institutionId = _extractInstitutionId(res, userData);
        final resolvedUsername =
            userData['username']?.toString().isNotEmpty == true
                ? userData['username'].toString()
                : username.trim();
        final linkedResidentId =
            userData['linked_resident_id']?.toString() ??
                userData['linkedResidentId']?.toString() ??
                '';

        final user = UserProfile(
          id: userData['id']?.toString() ??
              'user_${DateTime.now().millisecondsSinceEpoch}',
          username: resolvedUsername,
          fullName: userData['name']?.toString() ?? resolvedUsername,
          role: UserRole.visitingCaregiver,
          relation: 'Caregiver',
          phone: userData['phone_number']?.toString() ?? '',
          linkedResidentId: linkedResidentId,
        );

        await _persistSession(
          accessToken: token,
          refreshToken: refreshToken,
          institutionId: institutionId,
          user: user,
        );
        return user;
      }
    }

    throw const ApiException(
      statusCode: 500,
      message: 'Unexpected response while finalizing caregiver sign-up',
    );
  }

  @override
  Future<UserProfile> selectDemoProfile(String profileId) async {
    if (!kDebugMode) {
      throw const ApiException(
        statusCode: 403,
        message: 'Demo login is disabled in release builds.',
      );
    }
    final accounts = _cachedDemoAccounts ?? await getDemoAccounts();
    if (accounts.isEmpty) {
      throw const ApiException(
        statusCode: 404,
        message: 'No demo accounts available from server.',
      );
    }
    final acc = accounts.firstWhere(
      (a) => a.id == profileId || a.username == profileId,
      orElse: () => accounts.first,
    );

    final res = await _apiClient.post(
      '/auth/login',
      body: {
        'email': acc.email,
        'password': acc.password,
      },
    );

    if (res is Map<String, dynamic>) {
      final token = _extractAccessToken(res);
      if (token != null) {
        final refreshToken = _extractRefreshToken(res);
        final userData = res['user'] as Map<String, dynamic>? ?? {};
        final institutionId = _extractInstitutionId(res, userData);
        final roleStr = userData['role'] as String? ?? acc.role;
        final userRole = roleStr.toLowerCase() == 'admin'
            ? UserRole.admin
            : roleStr.toLowerCase() == 'caregiver' ||
                    acc.relation == 'Visiting Nurse'
                ? UserRole.visitingCaregiver
                : UserRole.familyMember;

        final user = UserProfile(
          id: userData['id']?.toString() ?? acc.id,
          username: acc.username,
          fullName: userData['name']?.toString() ?? acc.fullName,
          role: userRole,
          relation: acc.relation,
          phone: userData['phone_number']?.toString() ?? acc.phone,
          linkedResidentId: acc.linkedResidentId,
        );

        await _persistSession(
          accessToken: token,
          refreshToken: refreshToken,
          institutionId: institutionId,
          user: user,
        );
        return user;
      }
    }

    throw const ApiException(
      statusCode: 401,
      message: 'Failed to authenticate demo profile against backend.',
    );
  }

  @override
  Future<bool> refreshSession() async {
    final stored = await _tokenStorage.readSession();
    final refreshToken = _apiClient.refreshToken ?? stored?.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return false;
    }

    final epochAtStart = ApiClient.sessionEpoch;
    try {
      final res = await _apiClient.post(
        '/auth/refresh',
        body: {'refresh_token': refreshToken},
      );
      if (epochAtStart != ApiClient.sessionEpoch) {
        return false; // Session was cleared/logged out while refresh was in flight.
      }
      if (res is Map<String, dynamic>) {
        final newAccess = _extractAccessToken(res);
        if (newAccess == null) return false;
        final rotatedRefresh = _extractRefreshToken(res) ?? refreshToken;
        _apiClient.setAuthToken(newAccess, refreshToken: rotatedRefresh);
        await _tokenStorage.updateTokens(
          accessToken: newAccess,
          refreshToken: rotatedRefresh,
        );
        return true;
      }
    } on ApiException catch (e) {
      if (kDebugMode) {
        debugPrint(
            '[HttpAuthRepository] refreshSession failed (${e.statusCode}): ${e.message}');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[HttpAuthRepository] refreshSession error: $e');
      }
    }
    return false;
  }

  @override
  Future<UserProfile?> restoreSession({Duration? inactivityTimeout}) async {
    final stored = await _tokenStorage.readSession();
    if (stored == null || stored.accessToken.isEmpty) {
      return null;
    }

    // FR-011: Enforce HIPAA inactivity timeout across cold start / app kill.
    if (inactivityTimeout != null) {
      final elapsedMs =
          DateTime.now().millisecondsSinceEpoch - stored.lastActivityEpochMs;
      if (stored.lastActivityEpochMs <= 0 ||
          elapsedMs >= inactivityTimeout.inMilliseconds ||
          elapsedMs < 0) {
        await clearLocalSession();
        return null;
      }
    }

    // Fail closed if the persisted access JWT is expired and cannot be refreshed.
    if (_isJwtExpired(stored.accessToken) &&
        (stored.refreshToken == null || stored.refreshToken!.isEmpty)) {
      await clearLocalSession();
      return null;
    }

    _apiClient.setAuthToken(
      stored.accessToken,
      refreshToken: stored.refreshToken,
      isNewSession: true,
    );
    _apiClient.setActiveInstitutionId(stored.institutionId);
    if (stored.userProfileJson != null && stored.userProfileJson!.isNotEmpty) {
      try {
        final decoded = jsonDecode(stored.userProfileJson!);
        if (decoded is Map<String, dynamic>) {
          _currentUser = UserProfile.fromJson(decoded);
          return _currentUser;
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[HttpAuthRepository] Failed to parse stored user: $e');
        }
      }
    }
    return null;
  }

  @override
  Future<void> recordActivity(DateTime timestamp) async {
    await _tokenStorage.updateLastActivity(timestamp);
  }

  @override
  Future<void> clearLocalSession() async {
    _apiClient.clearAuthToken();
    _currentUser = null;
    await _tokenStorage.clearSession();
  }

  @override
  Future<void> logout() async {
    final stored = await _tokenStorage.readSession();
    final refreshToken = _apiClient.refreshToken ?? stored?.refreshToken;
    final accessToken = _apiClient.authToken ?? stored?.accessToken;

    // Atomically wipe local session and increment session epoch FIRST so
    // no in-flight refresh can resurrect tokens and offline force-close never leaves tokens on disk.
    await clearLocalSession();

    if ((accessToken != null && accessToken.isNotEmpty) ||
        (refreshToken != null && refreshToken.isNotEmpty)) {
      try {
        await _apiClient.post(
          '/auth/logout',
          extraHeaders: {
            if (accessToken != null && accessToken.isNotEmpty)
              'Authorization': 'Bearer $accessToken',
          },
          body: {
            if (refreshToken != null && refreshToken.isNotEmpty)
              'refresh_token': refreshToken,
          },
        );
      } catch (e) {
        // FR-009: Gracefully tolerate 404/501/offline errors; local tokens are already wiped.
        if (kDebugMode) {
          debugPrint(
              '[HttpAuthRepository] Server logout revocation skipped/failed: $e');
        }
      }
    }
  }

  @override
  Future<UserProfile?> getCurrentUser() async {
    return _currentUser;
  }
}
