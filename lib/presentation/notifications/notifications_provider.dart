import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/notification_repository.dart';
import '../../domain/entities/app_notification.dart';
import '../auth/auth_provider.dart';

class NotificationsState {
  final List<AppNotification> items;
  final int unreadCount;
  final bool isLoading;
  final String? errorMessage;

  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.isLoading = false,
    this.errorMessage,
  });

  List<AppNotification> get pendingFamilyAccessRequests => items
      .where((n) =>
          n.type == AppNotification.typeAccessRequested && !n.isResolved)
      .toList();

  NotificationsState copyWith({
    List<AppNotification>? items,
    int? unreadCount,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) =>
      NotificationsState(
        items: items ?? this.items,
        unreadCount: unreadCount ?? this.unreadCount,
        isLoading: isLoading ?? this.isLoading,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      );
}

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  final NotificationRepository _repo;
  final bool _isAuthenticated;
  int _loadToken = 0;

  NotificationsNotifier(this._repo, {required bool isAuthenticated})
      : _isAuthenticated = isAuthenticated,
        super(const NotificationsState()) {
    if (_isAuthenticated) {
      refresh();
    }
  }

  Future<void> refresh() async {
    if (!mounted) return;
    final token = ++_loadToken;
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await _repo.listNotifications(limit: 50);
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        items: res.notifications,
        unreadCount: res.unreadCount,
        isLoading: false,
      );
    } catch (_) {
      if (!mounted || token != _loadToken) return;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Could not load notifications right now.',
      );
    }
  }

  Future<void> markRead(String notificationId) async {
    try {
      final wasUnread =
          state.items.any((n) => n.id == notificationId && n.isUnread);
      await _repo.markRead(notificationId);
      if (!mounted) return;
      ++_loadToken;
      final now = DateTime.now().toUtc();
      final updated = state.items
          .map((n) =>
              n.id == notificationId && n.isUnread ? n.copyWith(readAt: now) : n)
          .toList();
      final nextUnread = wasUnread
          ? (state.unreadCount > 0 ? state.unreadCount - 1 : 0)
          : state.unreadCount;
      state = state.copyWith(items: updated, unreadCount: nextUnread);
    } catch (_) {}
  }

  Future<void> markAllRead() async {
    try {
      await _repo.markAllRead();
      if (!mounted) return;
      ++_loadToken;
      final now = DateTime.now().toUtc();
      final updated = state.items
          .map((n) => n.isUnread ? n.copyWith(readAt: now) : n)
          .toList();
      state = state.copyWith(items: updated, unreadCount: 0);
    } catch (_) {}
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  final repo = ref.watch(notificationRepositoryProvider);
  return NotificationsNotifier(
    repo,
    isAuthenticated: userId != null,
  );
});
