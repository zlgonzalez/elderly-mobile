/// Recipient-scoped in-app notification (FR-015, FR-017, FR-018a).
class AppNotification {
  static const typeAccessRequested = 'caregiver_access.requested';
  static const typeAccessApproved = 'caregiver_access.approved';
  static const typeAccessDeclined = 'caregiver_access.declined';
  static const typeAccessExpired = 'caregiver_access.expired';
  static const typeAccessRemoved = 'caregiver_access.removed';
  static const typeInstitutionNotice = 'caregiver_access.institution_notice';

  final String id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic> payload;
  final String link;
  final DateTime createdAt;
  final DateTime? readAt;
  final DateTime? resolvedAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    this.payload = const {},
    this.link = '',
    required this.createdAt,
    this.readAt,
    this.resolvedAt,
  });

  bool get isUnread => readAt == null;
  bool get isResolved => resolvedAt != null;
  String? get requestId => payload['request_id']?.toString();
  String? get patientId => payload['patient_id']?.toString();
  String? get patientLabel => payload['patient_label']?.toString();
  String? get actorLabel => payload['actor_label']?.toString();

  AppNotification copyWith({
    DateTime? readAt,
    DateTime? resolvedAt,
  }) =>
      AppNotification(
        id: id,
        type: type,
        title: title,
        body: body,
        payload: payload,
        link: link,
        createdAt: createdAt,
        readAt: readAt ?? this.readAt,
        resolvedAt: resolvedAt ?? this.resolvedAt,
      );

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        body: json['body']?.toString() ?? '',
        payload: json['payload'] is Map<String, dynamic>
            ? Map<String, dynamic>.from(json['payload'] as Map<String, dynamic>)
            : const {},
        link: json['link']?.toString() ?? '',
        createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
            DateTime.now().toUtc(),
        readAt: json['read_at'] != null
            ? DateTime.tryParse(json['read_at'].toString())
            : null,
        resolvedAt: json['resolved_at'] != null
            ? DateTime.tryParse(json['resolved_at'].toString())
            : null,
      );
}

/// Paginated list response from GET /api/v1/notifications.
class NotificationListResult {
  final List<AppNotification> notifications;
  final int unreadCount;

  const NotificationListResult({
    this.notifications = const [],
    this.unreadCount = 0,
  });

  factory NotificationListResult.fromJson(Map<String, dynamic> json) =>
      NotificationListResult(
        notifications: (json['notifications'] as List<dynamic>?)
                ?.map((e) =>
                    AppNotification.fromJson(e as Map<String, dynamic>))
                .toList() ??
            const [],
        unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      );
}
