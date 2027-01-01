import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/core/network/telemetry_http_client.dart';
import 'package:elderly_mobile/core/security/inactivity_timeout_controller.dart';
import 'package:elderly_mobile/core/security/secure_token_storage.dart';
import 'package:elderly_mobile/core/telemetry/config/telemetry_category.dart';
import 'package:elderly_mobile/core/telemetry/privacy/pii_sanitizer.dart';
import 'package:elderly_mobile/core/telemetry/telemetry_service.dart';
import 'package:elderly_mobile/data/repositories/ai_assistant_repository.dart';
import 'package:elderly_mobile/presentation/ai_assistant/ai_assistant_provider.dart';

class _SlowStreamAiRepo implements AiAssistantRepository {
  final StreamController<String> controller = StreamController<String>();
  String? lastResidentContext;

  @override
  Stream<String> streamResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) {
    lastResidentContext = residentContext;
    return controller.stream;
  }

  @override
  Future<String> getResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) async =>
      'ok';
}

void main() {
  setUp(() {
    ApiClient.resetForTesting();
  });

  tearDown(() {
    ApiClient.resetForTesting();
  });

  test('ApiClient stale-epoch 401 never replays under User B or wipes User B session',
      () async {
    final userARequestStarted = Completer<void>();
    final releaseUserA401 = Completer<void>();
    int refreshCalls = 0;
    int unauthorizedCalls = 0;
    final sentAuthHeaders = <String?>[];

    final mockHttp = MockClient((req) async {
      sentAuthHeaders.add(req.headers['Authorization']);
      if (req.headers['Authorization'] == 'Bearer token-user-A') {
        userARequestStarted.complete();
        await releaseUserA401.future;
        return http.Response('{"error":"expired"}', 401);
      }
      return http.Response(jsonEncode({'ok': true}), 200);
    });

    final client = ApiClient(
      baseUrl: 'https://api.kubonorth.com/api/v1',
      httpClient: mockHttp,
      onRefreshToken: () async {
        refreshCalls++;
        return true;
      },
      onUnauthorized: () {
        unauthorizedCalls++;
      },
    );

    client.setAuthToken('token-user-A', isNewSession: true);
    final userAFuture = client.post('/memories', body: {'title': 'Private A'});
    await userARequestStarted.future;

    // User A logs out and User B logs in while User A's request is still in flight.
    client.clearAuthToken();
    client.setAuthToken('token-user-B', isNewSession: true);

    releaseUserA401.complete();

    await expectLater(userAFuture, throwsA(isA<ApiException>()));
    expect(refreshCalls, 0);
    expect(unauthorizedCalls, 0);
    expect(ApiClient.sharedAuthToken, 'token-user-B');
    expect(sentAuthHeaders, ['Bearer token-user-A']);
  });

  test('ApiClient rejects path traversal segments (..)', () async {
    final client = ApiClient(
      baseUrl: 'https://api.kubonorth.com/api/v1',
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );

    await expectLater(
      client.get('/patients/../admin/secret'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 400)),
    );
  });

  test('AiAssistantNotifier cancels active stream on dispose without crashing',
      () async {
    final repo = _SlowStreamAiRepo();
    final notifier = AiAssistantNotifier(
      repository: repo,
      residentName: 'Margaret Thompson',
      residentId: 'res_margaret',
    );

    final sendFuture = notifier.sendMessage('Hello', contextScreen: 'Portal');
    repo.controller.add('Hello ');
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(repo.lastResidentContext, 'res_margaret');

    // Dispose mid-stream; emitting more chunks or errors must not throw StateError.
    notifier.dispose();
    repo.controller.add('world');
    repo.controller.addError(Exception('boom'));
    await repo.controller.close();
    await sendFuture.timeout(const Duration(milliseconds: 100), onTimeout: () {});
  });

  test('InactivityTimeoutController fails closed when device clock moves backward',
      () {
    var now = DateTime.utc(2026, 6, 1, 12, 0, 0);
    var timedOut = false;

    final controller = InactivityTimeoutController(
      timeout: const Duration(minutes: 15),
      clock: () => now,
      onWarningStart: () {},
      onTimeout: () => timedOut = true,
    );
    addTearDown(controller.dispose);

    controller.start();
    controller.handleLifecycleChange(AppLifecycleState.paused);

    // Move wall clock backward by 10 minutes
    now = now.subtract(const Duration(minutes: 10));
    controller.handleLifecycleChange(AppLifecycleState.resumed);

    expect(timedOut, isTrue);
  });

  test('AuthSessionTokens.fromJson fails closed when lastActivityEpochMs is missing',
      () {
    final tokens = AuthSessionTokens.fromJson({'accessToken': 'tok'});
    expect(tokens.lastActivityEpochMs, 0);
  });

  test('PIISanitizer redacts camelCase keys and phone numbers without clobbering nested_object',
      () {
    final sanitizer = PIISanitizer();
    final out = sanitizer.sanitizeMap({
      'residentId': 'res-123',
      'firstName': 'Margaret',
      'clinicalNotes': 'Call 555-123-4567',
      'nested_object': {'message': 'Reach me at 555-123-4567'},
    });

    expect(out['residentId'], isNot('res-123'));
    expect((out['residentId'] as String).length, 64);
    expect(out['firstName'], '[REDACTED]');
    expect(out['clinicalNotes'], '[REDACTED]');
    expect(
      (out['nested_object'] as Map<String, dynamic>)['message'],
      'Reach me at [REDACTED_PHONE]',
    );
  });

  test('TelemetryHttpClient sanitizes non-UUID resource slugs in routes',
      () async {
    TelemetryService.instance.resetForTesting();
    TelemetryService.instance.configManager.applyDebugOverride(
      TelemetryCategory.networkTracing,
      enabled: true,
      sampleRate: 1.0,
    );
    final client = TelemetryHttpClient(
      inner: MockClient((_) async => http.Response('{}', 200)),
    );
    await client.get(
      Uri.parse('https://api.kubonorth.com/api/v1/patients/res_margaret/caregiver-access'),
    );
    final events = TelemetryService.instance.stagedEvents;
    expect(events, isNotEmpty);
    expect(
      events.last.payload['route'],
      '/api/v1/patients/{id}/caregiver-access',
    );
    TelemetryService.instance.configManager.clearDebugOverrides();
    TelemetryService.instance.resetForTesting();
  });
}
