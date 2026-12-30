import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:elderly_mobile/core/network/api_client.dart';
import 'package:elderly_mobile/data/repositories/http_notification_repository.dart';
import 'package:elderly_mobile/data/repositories/mock_notification_repository.dart';
import 'package:elderly_mobile/domain/entities/app_notification.dart';
import 'package:elderly_mobile/presentation/notifications/notifications_provider.dart';

void main() {
  test('HttpNotificationRepository parses list and calls read endpoints',
      () async {
    final calls = <String>[];
    final mockHttp = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.method == 'GET') {
        return http.Response(
          jsonEncode({
            'notifications': [
              {
                'id': 'n-1',
                'type': 'caregiver_access.requested',
                'title': 'Nurse Jane asked to care for Margaret T.',
                'body': 'Visiting nurse · Approve to grant access.',
                'payload': {'request_id': 'req-1', 'patient_id': 'pat-1'},
                'link': '/caregiver-requests/req-1',
                'created_at': '2026-12-30T12:00:00Z',
                'read_at': null,
                'resolved_at': null,
              }
            ],
            'unread_count': 1,
          }),
          200,
        );
      }
      return http.Response('', 204);
    });

    final client = ApiClient(
      baseUrl: 'http://localhost:8080/api/v1',
      httpClient: mockHttp,
    );
    final repo = HttpNotificationRepository(apiClient: client);

    final list = await repo.listNotifications();
    expect(list.unreadCount, 1);
    expect(list.notifications.single.requestId, 'req-1');

    await repo.markRead('n-1');
    await repo.markAllRead();
    expect(calls, [
      'GET /api/v1/notifications',
      'POST /api/v1/notifications/n-1/read',
      'POST /api/v1/notifications/read-all',
    ]);
  });

  test('NotificationsNotifier updates unread count on markRead and markAllRead',
      () async {
    final repo = MockNotificationRepository(initialItems: [
      AppNotification(
        id: 'n-1',
        type: AppNotification.typeAccessRequested,
        title: 'Nurse Jane asked to care for Robert C.',
        body: 'Visiting nurse',
        payload: const {'request_id': 'req-1'},
        createdAt: DateTime.utc(2026, 12, 30),
      ),
      AppNotification(
        id: 'n-2',
        type: AppNotification.typeAccessApproved,
        title: 'Approved',
        body: 'You have access',
        createdAt: DateTime.utc(2026, 12, 29),
      ),
    ]);
    final notifier = NotificationsNotifier(repo, isAuthenticated: false);
    await notifier.refresh();
    expect(notifier.state.unreadCount, 2);
    expect(notifier.state.pendingFamilyAccessRequests, hasLength(1));

    await notifier.markRead('n-1');
    expect(notifier.state.unreadCount, 1);

    await notifier.markAllRead();
    expect(notifier.state.unreadCount, 0);
  });
}
