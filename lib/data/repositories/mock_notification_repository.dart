import '../../domain/entities/app_notification.dart';
import 'notification_repository.dart';

class MockNotificationRepository implements NotificationRepository {
  final List<AppNotification> _items;

  MockNotificationRepository({List<AppNotification>? initialItems})
      : _items = List.of(initialItems ?? const []);

  @override
  Future<NotificationListResult> listNotifications({
    bool? unread,
    int limit = 50,
    DateTime? before,
  }) async {
    await Future.delayed(const Duration(milliseconds: 20));
    final unreadCount = _items.where((n) => n.isUnread).length;
    var filtered = _items.where((n) {
      if (unread != null && n.isUnread != unread) return false;
      if (before != null && !n.createdAt.isBefore(before)) return false;
      return true;
    }).toList();
    if (filtered.length > limit) {
      filtered = filtered.sublist(0, limit);
    }
    return NotificationListResult(
      notifications: filtered,
      unreadCount: unreadCount,
    );
  }

  @override
  Future<void> markRead(String notificationId) async {
    final idx = _items.indexWhere((n) => n.id == notificationId);
    if (idx >= 0 && _items[idx].isUnread) {
      _items[idx] = _items[idx].copyWith(readAt: DateTime.now().toUtc());
    }
  }

  @override
  Future<void> markAllRead() async {
    final now = DateTime.now().toUtc();
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].isUnread) {
        _items[i] = _items[i].copyWith(readAt: now);
      }
    }
  }
}
