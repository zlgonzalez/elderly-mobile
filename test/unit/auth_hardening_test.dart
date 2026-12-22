import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/core/security/secure_token_storage.dart';
import 'package:elderly_mobile/data/repositories/http_auth_repository.dart';

void main() {
  setUp(() {
    ApiClient.resetForTesting();
  });

  group('Auth Hardening & Session Lifecycle (FR-001, FR-006, FR-007, FR-008, FR-009, FR-010)', () {
    test('FR-006: Changing ApiClient baseUrl clears shared auth tokens immediately', () {
      final clientA = ApiClient(baseUrl: 'https://server-a.kubocare.app/api/v1');
      clientA.setAuthToken('secret-token-a', refreshToken: 'refresh-a');
      expect(ApiClient.sharedAuthToken, 'secret-token-a');

      final clientB = ApiClient(baseUrl: 'https://server-b.kubocare.app/api/v1');
      expect(clientB.authToken, isNull);
      expect(clientB.refreshToken, isNull);
      expect(ApiClient.sharedAuthToken, isNull);
    });

    test('FR-008: Concurrent 401 responses coalesce into a single /auth/refresh call and retry', () async {
      int refreshCalls = 0;
      String currentValidToken = 'new-access-token';
      final storage = InMemorySecureTokenStorage();
      await storage.saveSession(
        AuthSessionTokens(
          accessToken: 'expired-token',
          refreshToken: 'valid-refresh-token',
          lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/auth/refresh')) {
          refreshCalls++;
          await Future.delayed(const Duration(milliseconds: 30));
          return http.Response(
            jsonEncode({
              'token': currentValidToken,
              'refresh_token': 'rotated-refresh-token',
            }),
            200,
          );
        }
        final authHeader = request.headers['Authorization'];
        if (authHeader == 'Bearer $currentValidToken') {
          return http.Response(jsonEncode({'ok': true}), 200);
        }
        return http.Response(jsonEncode({'error': 'expired'}), 401);
      });

      late HttpAuthRepository authRepo;
      final apiClient = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'expired-token',
        initialRefreshToken: 'valid-refresh-token',
        httpClient: mockHttp,
        onRefreshToken: () => authRepo.refreshSession(),
      );
      authRepo = HttpAuthRepository(
        apiClient: apiClient,
        tokenStorage: storage,
      );

      final results = await Future.wait([
        apiClient.get('/patients'),
        apiClient.get('/moods'),
        apiClient.get('/memories'),
      ]);

      expect(refreshCalls, 1);
      expect(results.every((r) => (r as Map)['ok'] == true), isTrue);
      final persisted = await storage.readSession();
      expect(persisted?.accessToken, 'new-access-token');
      expect(persisted?.refreshToken, 'rotated-refresh-token');
    });

    test('FR-010: Unrecoverable 401 triggers onUnauthorized and clears local tokens', () async {
      bool unauthorizedCalled = false;
      final mockHttp = MockClient((request) async {
        return http.Response(jsonEncode({'error': 'invalid token'}), 401);
      });

      final apiClient = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'stale-token',
        httpClient: mockHttp,
        onRefreshToken: () async => false,
        onUnauthorized: () {
          unauthorizedCalled = true;
        },
      );

      await expectLater(
        () => apiClient.get('/patients'),
        throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 401)),
      );
      expect(unauthorizedCalled, isTrue);
      expect(apiClient.authToken, isNull);
    });

    test('FR-009: logout invokes POST /auth/logout and wipes local tokens even when offline', () async {
      bool logoutEndpointCalled = false;
      final storage = InMemorySecureTokenStorage();
      await storage.saveSession(
        AuthSessionTokens(
          accessToken: 'tok-1',
          refreshToken: 'ref-1',
          lastActivityEpochMs: DateTime.now().millisecondsSinceEpoch,
        ),
      );

      final mockHttp = MockClient((request) async {
        if (request.url.path.endsWith('/auth/logout')) {
          logoutEndpointCalled = true;
          throw const SocketException('Offline');
        }
        return http.Response('{}', 200);
      });

      final apiClient = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        initialAuthToken: 'tok-1',
        initialRefreshToken: 'ref-1',
        httpClient: mockHttp,
      );
      final repo = HttpAuthRepository(
        apiClient: apiClient,
        tokenStorage: storage,
      );

      await repo.logout();

      expect(logoutEndpointCalled, isTrue);
      expect(apiClient.authToken, isNull);
      expect(await storage.readSession(), isNull);
    });

    test('FR-007 & FR-024: login persists tokens and does not assign hardcoded resident UUID', () async {
      final storage = InMemorySecureTokenStorage();
      final mockHttp = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'token': 'jwt-live-1',
            'refresh_token': 'ref-live-1',
            'user': {
              'id': 'u-42',
              'username': 'nurse.clara',
              'name': 'Nurse Clara',
              'role': 'caregiver',
            },
          }),
          200,
        );
      });

      final apiClient = ApiClient(
        baseUrl: 'https://api.kubocare.app/api/v1',
        httpClient: mockHttp,
      );
      final repo = HttpAuthRepository(
        apiClient: apiClient,
        tokenStorage: storage,
      );

      final user = await repo.loginWithCredentials('nurse.clara', 'secret123');
      expect(user, isNotNull);
      expect(user!.linkedResidentId, isNot('3b471508-d528-4cfb-a9e0-4ac4b06eeec9'));

      final persisted = await storage.readSession();
      expect(persisted?.accessToken, 'jwt-live-1');
      expect(persisted?.refreshToken, 'ref-live-1');

      final restored = await repo.restoreSession();
      expect(restored?.username, 'nurse.clara');
    });
  });
}
