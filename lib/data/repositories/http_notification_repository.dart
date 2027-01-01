import '../../core/network/api_client.dart';
import '../../domain/entities/app_notification.dart';
import 'notification_repository.dart';

class HttpNotificationRepository implements NotificationRepository {
  final ApiClient _apiClient;

  HttpNotificationRepository({required ApiClient apiClient})
      : _apiClient = apiClient;

  @override
  Future<NotificationListResult> listNotifications({
    bool? unread,
    int limit = 50,
    DateTime? before,
  }) async {
    final params = <String, dynamic>{'limit': limit};
    if (unread != null) params['unread'] = unread.toString();
    if (before != null) params['before'] = before.toUtc().toIso8601String();
    final res =
        await _apiClient.get('/notifications', queryParameters: params);
    if (res is Map<String, dynamic>) {
      return NotificationListResult.fromJson(res);
    }
    return const NotificationListResult();
  }

  @override
  Future<void> markRead(String notificationId) async {
    final safeId = Uri.encodeComponent(notificationId);
    await _apiClient.post('/notifications/$safeId/read');
  }

  @override
  Future<void> markAllRead() async {
    await _apiClient.post('/notifications/read-all');
  }
}
