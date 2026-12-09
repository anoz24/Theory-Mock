import 'package:equatable/equatable.dart';
import '../../../data/models/attempt_notification.dart';

export '../../../data/models/attempt_notification.dart';

enum NotificationPermissionStatus { unknown, granted, denied }

class NotificationsState extends Equatable {
  final AttemptNotification? latestNotification;
  final List<AttemptNotification> history;
  final int unreadCount;
  final NotificationNavigationTarget? pendingNavigation;
  final NotificationPermissionStatus permissionStatus;

  const NotificationsState({
    this.latestNotification,
    this.history = const [],
    this.unreadCount = 0,
    this.pendingNavigation,
    this.permissionStatus = NotificationPermissionStatus.unknown,
  });

  NotificationsState copyWith({
    AttemptNotification? latestNotification,
    bool clear = false,
    List<AttemptNotification>? history,
    int? unreadCount,
    NotificationNavigationTarget? pendingNavigation,
    bool clearPendingNavigation = false,
    NotificationPermissionStatus? permissionStatus,
  }) {
    return NotificationsState(
      latestNotification:
          clear ? null : (latestNotification ?? this.latestNotification),
      history: history ?? this.history,
      unreadCount: unreadCount ?? this.unreadCount,
      pendingNavigation: clearPendingNavigation
          ? null
          : (pendingNavigation ?? this.pendingNavigation),
      permissionStatus: permissionStatus ?? this.permissionStatus,
    );
  }

  @override
  List<Object?> get props => [
        latestNotification,
        history,
        unreadCount,
        pendingNavigation,
        permissionStatus,
      ];
}
