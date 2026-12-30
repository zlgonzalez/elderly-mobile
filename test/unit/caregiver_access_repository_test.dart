import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/data/repositories/caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/http_caregiver_access_repository.dart';
import 'package:elderly_mobile/data/repositories/http_resident_repository.dart';
import 'package:elderly_mobile/domain/entities/caregiver_access.dart';

void main() {
  group('HttpResidentRepository & HttpCaregiverAccessRepository contracts', () {
    test('createResident sends Idempotency-Key and never falls back to fixtures',
        () async {
      String? capturedKey;
      final mockHttp = MockClient((req) async {
        capturedKey = req.headers['Idempotency-Key'];
        expect(req.url.path, '/api/v1/patients/');
        return http.Response(
          jsonEncode({
            'id': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
            'first_name': 'Eleanor',
            'last_name': 'Vance',
            'full_name': 'Eleanor Vance',
            'date_of_birth': '1942-05-14',
            'access_source': 'created',
            'is_demo': false,
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });
      final client = ApiClient(
        baseUrl: 'http://localhost:8080/api/v1',
        httpClient: mockHttp,
      );
      final repo = HttpResidentRepository(apiClient: client);

      final created = await repo.createResident(
        CreateResidentInput(
          firstName: 'Eleanor',
          lastName: 'Vance',
          dateOfBirth: DateTime(1942, 5, 14),
        ),
        idempotencyKey: 'idem-123',
      );

      expect(capturedKey, 'idem-123');
      expect(created.id, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
      expect(created.name, 'Eleanor Vance');
      expect(created.accessSource, 'created');
      expect(created.isDemo, false);
      expect(created.biography, isEmpty,
          reason: 'FR-001a: must never leak Margaret fixture fields');
    });

    test('lookupResident parses match and neutral no_match', () async {
      final mockHttp = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (body['full_name'] == 'Robert Chen') {
          return http.Response(
            jsonEncode({
              'result': 'match',
              'resident': {
                'id': 'pat-1',
                'display_name': 'Robert C.',
                'age': 80,
                'avatar_url': '/api/v1/media/avatars/robert.png',
                'is_demo': false,
              },
              'relationship': 'none',
              'approval_available': true,
              'lookup_token': 'tok-abc',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'result': 'no_match'}), 200);
      });
      final client = ApiClient(
        baseUrl: 'http://localhost:8080/api/v1',
        httpClient: mockHttp,
      );
      final repo = HttpCaregiverAccessRepository(apiClient: client);

      final match = await repo.lookupResident(
        fullName: 'Robert Chen',
        dateOfBirth: '1946-03-02',
      );
      expect(match.matched, true);
      expect(match.resident?.displayName, 'Robert C.');
      expect(match.approvalAvailable, true);
      expect(match.lookupToken, 'tok-abc');

      final miss = await repo.lookupResident(
        fullName: 'Unknown Person',
        dateOfBirth: '1946-03-02',
      );
      expect(miss.matched, false);
      expect(miss.resident, isNull);
    });

    test('mapCaregiverAccessError maps 429, cooldown (<1h and >=1h), cap, and already_decided',
        () {
      expect(
        mapCaregiverAccessError(const ApiException(
          statusCode: 429,
          message: 'rate limit',
          body: {'code': 'rate_limited'},
          retryAfterSeconds: 45,
        )),
        contains('45 seconds'),
      );

      // Cooldown < 1 hour displays minutes, never "0 hours"
      expect(
        mapCaregiverAccessError(const ApiException(
          statusCode: 409,
          message: 'cooldown',
          body: {'code': 'cooldown_active', 'retry_after_seconds': 900},
          retryAfterSeconds: 900,
        )),
        contains('15 minutes'),
      );

      // Cooldown >= 1 hour displays hours
      expect(
        mapCaregiverAccessError(const ApiException(
          statusCode: 409,
          message: 'cooldown',
          body: {'code': 'cooldown_active', 'retry_after_seconds': 7200},
          retryAfterSeconds: 7200,
        )),
        contains('2 hours'),
      );

      expect(
        mapCaregiverAccessError(const ApiException(
          statusCode: 409,
          message: 'limit',
          body: {'code': 'pending_limit_reached', 'limit': 5},
        )),
        contains('5 pending requests'),
      );

      expect(
        mapCaregiverAccessError(const ApiException(
          statusCode: 409,
          message: 'decided',
          body: {'code': 'already_decided', 'decided_by_name': 'Sarah Thompson'},
        )),
        contains('Sarah Thompson'),
      );
    });
  });
}
