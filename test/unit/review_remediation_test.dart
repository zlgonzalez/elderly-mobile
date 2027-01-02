import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/core/network/authenticated_media_service.dart';
import 'package:elderly_mobile/data/repositories/ai_assistant_repository.dart';
import 'package:elderly_mobile/presentation/ai_assistant/ai_assistant_provider.dart';
import 'package:elderly_mobile/presentation/shared/widgets/kubo_authorized_image.dart';

// 1x1 transparent PNG
final Uint8List _valid1x1Png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

class _HangingStreamAiRepo implements AiAssistantRepository {
  final StreamController<String> controller = StreamController<String>();

  @override
  Future<String> getResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) async =>
      'ok';

  @override
  Stream<String> streamResponse(
    String prompt, {
    String? residentContext,
    String? screenContext,
  }) =>
      controller.stream;
}

void main() {
  group('AuthenticatedMediaService (C-02)', () {
    test('resolves R2 presigned JSON with Bearer auth and caches until expiry buffer',
        () async {
      var now = DateTime.utc(2027, 1, 1, 12, 0, 0);
      var callCount = 0;
      String? capturedAuth;

      final mockHttp = MockClient((request) async {
        callCount++;
        capturedAuth = request.headers['Authorization'];
        expect(request.url.path, '/api/v1/media/memories/photo1.jpg');
        return http.Response(
          jsonEncode({
            'url': 'https://r2.example.com/signed/photo1.jpg?sig=abc$callCount',
            'expires_at': now.add(const Duration(minutes: 5)).toIso8601String(),
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final store = ApiSessionStore();
      final client = ApiClient(
        baseUrl: 'https://api.kubonorth.com/api/v1',
        sessionStore: store,
        initialAuthToken: 'jwt-token-1',
        httpClient: mockHttp,
      );
      final service = AuthenticatedMediaService(
        client,
        now: () => now,
      );

      // First call fetches presigned URL
      final first = await service.resolve(
        'https://api.kubonorth.com/api/v1/media/memories/photo1.jpg',
      );
      expect(first.isNetwork, isTrue);
      expect(first.networkUrl, 'https://r2.example.com/signed/photo1.jpg?sig=abc1');
      expect(capturedAuth, 'Bearer jwt-token-1');
      expect(callCount, 1);

      // Second call within TTL uses cache
      now = now.add(const Duration(minutes: 2));
      final second = await service.resolve('/api/v1/media/memories/photo1.jpg');
      expect(second.networkUrl, first.networkUrl);
      expect(callCount, 1);

      // After expiry buffer (4m35s >= 5m - 30s), re-fetches
      now = now.add(const Duration(minutes: 2, seconds: 35));
      final third = await service.resolve('/api/v1/media/memories/photo1.jpg');
      expect(third.networkUrl, 'https://r2.example.com/signed/photo1.jpg?sig=abc2');
      expect(callCount, 2);

      // Session epoch change invalidates cached URL immediately
      client.setAuthToken('jwt-token-2', isNewSession: true);
      final fourth = await service.resolve('/api/v1/media/memories/photo1.jpg');
      expect(fourth.networkUrl, 'https://r2.example.com/signed/photo1.jpg?sig=abc3');
      expect(capturedAuth, 'Bearer jwt-token-2');
      expect(callCount, 3);
    });

    test('resolves local dev direct image/* bytes with Bearer auth', () async {
      String? capturedAuth;
      final mockHttp = MockClient((request) async {
        capturedAuth = request.headers['Authorization'];
        expect(request.url.path, '/api/v1/media/avatars/res_1.png');
        return http.Response.bytes(
          _valid1x1Png,
          200,
          headers: {'content-type': 'image/png'},
        );
      });

      final store = ApiSessionStore();
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8080/api/v1',
        sessionStore: store,
        initialAuthToken: 'dev-jwt',
        httpClient: mockHttp,
      );
      final service = AuthenticatedMediaService(client);

      final resolved = await service.resolve('/api/v1/media/avatars/res_1.png');
      expect(resolved.isBytes, isTrue);
      expect(resolved.bytes, equals(_valid1x1Png));
      expect(capturedAuth, 'Bearer dev-jwt');
    });

    test('passes external non-API https URLs straight through without calling ApiClient',
        () async {
      var callCount = 0;
      final mockHttp = MockClient((_) async {
        callCount++;
        return http.Response('unexpected', 500);
      });

      final client = ApiClient(
        baseUrl: 'https://api.kubonorth.com/api/v1',
        sessionStore: ApiSessionStore(),
        httpClient: mockHttp,
      );
      final service = AuthenticatedMediaService(client);

      final resolved = await service.resolve('https://cdn.other.org/pic.jpg');
      expect(resolved.isNetwork, isTrue);
      expect(resolved.networkUrl, 'https://cdn.other.org/pic.jpg');
      expect(callCount, 0);
    });
  });

  group('KuboAuthorizedImage widget (C-02 & M-11)', () {
    testWidgets('renders authenticated direct-byte image with DPR-scaled cacheWidth/cacheHeight',
        (tester) async {
      final mockHttp = MockClient((request) async {
        return http.Response.bytes(
          _valid1x1Png,
          200,
          headers: {'content-type': 'image/png'},
        );
      });
      final store = ApiSessionStore();
      final client = ApiClient(
        baseUrl: 'https://api.kubonorth.com/api/v1',
        sessionStore: store,
        initialAuthToken: 'jwt-1',
        httpClient: mockHttp,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(client),
          ],
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(size: Size(400, 800), devicePixelRatio: 2.0),
              child: Scaffold(
                body: KuboAuthorizedImage(
                  url: '/api/v1/media/memories/test.png',
                  width: 120,
                  height: 80,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final imageFinder = find.byType(Image);
      expect(imageFinder, findsOneWidget);
      final imageWidget = tester.widget<Image>(imageFinder);
      expect(imageWidget.image, isA<ResizeImage>());
      final resize = imageWidget.image as ResizeImage;
      expect(resize.width, 240); // 120 * 2.0 DPR
      expect(resize.height, 160); // 80 * 2.0 DPR
    });
  });

  group('AiAssistantNotifier Completer leak (M-11)', () {
    test('sendMessage completes cleanly when clearHistory() is called mid-stream',
        () async {
      final repo = _HangingStreamAiRepo();
      final notifier = AiAssistantNotifier(
        repository: repo,
        residentName: 'Margaret',
      );
      addTearDown(() async {
        await repo.controller.close();
      });

      final future = notifier.sendMessage('Hello Kubo');
      repo.controller.add('Partial ');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      notifier.clearHistory();

      await expectLater(
        future.timeout(const Duration(seconds: 1)),
        completes,
      );
      expect(notifier.state.isGenerating, isFalse);
      notifier.dispose();
    });

    test('sendMessage completes cleanly when dispose() is called mid-stream',
        () async {
      final repo = _HangingStreamAiRepo();
      final notifier = AiAssistantNotifier(
        repository: repo,
        residentName: 'Margaret',
      );
      addTearDown(() async {
        await repo.controller.close();
      });

      final future = notifier.sendMessage('Hello Kubo');
      repo.controller.add('Partial ');
      await Future<void>.delayed(const Duration(milliseconds: 10));

      notifier.dispose();

      await expectLater(
        future.timeout(const Duration(seconds: 1)),
        completes,
      );
    });
  });

  group('ApiSessionStore isolation (L-04)', () {
    test('isolated ApiSessionStore instances do not leak tokens between clients', () {
      final storeA = ApiSessionStore();
      final storeB = ApiSessionStore();

      final clientA = ApiClient(
        baseUrl: 'https://api.kubonorth.com/api/v1',
        sessionStore: storeA,
      );
      final clientB = ApiClient(
        baseUrl: 'https://api.kubonorth.com/api/v1',
        sessionStore: storeB,
      );

      clientA.setAuthToken('token-a', isNewSession: true);
      expect(storeA.authToken, 'token-a');
      expect(storeB.authToken, isNull);
      expect(clientB.authToken, isNull);

      clientA.clearAuthToken();
      expect(storeA.authToken, isNull);
    });
  });
}
