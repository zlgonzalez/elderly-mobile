import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_client.dart';
import '../../domain/entities/app_notification.dart';
import 'http_notification_repository.dart';
import 'mock_notification_repository.dart';

abstract class NotificationRepository {
  Future<NotificationListResult> listNotifications({
    bool? unread,
    int limit = 50,
    DateTime? before,
  });

  Future<void> markRead(String notificationId);

  Future<void> markAllRead();
}

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final config = ref.watch(appConfigProvider);
  if (config.useMockData) {
    return MockNotificationRepository();
  }
  return HttpNotificationRepository(apiClient: ref.watch(apiClientProvider));
});
