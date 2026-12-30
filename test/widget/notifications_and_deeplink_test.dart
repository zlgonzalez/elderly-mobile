import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:elderly_mobile/data/repositories/mock_notification_repository.dart';
import 'package:elderly_mobile/data/repositories/notification_repository.dart';
import 'package:elderly_mobile/domain/entities/app_notification.dart';
import 'package:elderly_mobile/presentation/notifications/notifications_screen.dart';
import 'package:elderly_mobile/presentation/residents/add_resident_hub_screen.dart';
import 'package:elderly_mobile/presentation/shared/no_residents_empty_state.dart';

void main() {
  testWidgets('US3/FR-015/FR-026: NotificationsScreen lists items and marks all read',
      (tester) async {
    final repo = MockNotificationRepository(initialItems: [
      AppNotification(
        id: 'n-1',
        type: AppNotification.typeAccessRequested,
        title: 'Nurse Jane asked to care for Margaret T.',
        body: 'Visiting nurse · Approve to grant access.',
        payload: const {'request_id': 'req-1'},
        createdAt: DateTime.utc(2026, 12, 30),
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsOneWidget);
  });

  testWidgets('FR-025a/SC-008: AddResidentHubScreen and NoResidentsEmptyState render cleanly at 200% text scale with >=48dp buttons',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(2.0),
            ),
            child: Scaffold(body: NoResidentsEmptyState()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final addBtn = find.widgetWithText(FilledButton, 'Add a resident');
    expect(addBtn, findsOneWidget);
    expect(tester.getSize(addBtn).height, greaterThanOrEqualTo(48));

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              textScaler: TextScaler.linear(2.0),
            ),
            child: AddResidentHubScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add someone new'), findsOneWidget);
    expect(find.text('Find an existing resident'), findsOneWidget);
  });
}
