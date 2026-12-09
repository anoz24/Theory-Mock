import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/repositories/exams_repository.dart';
import '../../../data/repositories/notifications_repository.dart';
import 'notifications_state.dart';

class NotificationsCubit extends Cubit<NotificationsState> {
  final NotificationsRepository notificationsRepository;
  final ExamsRepository? examsRepository;

  StreamSubscription<AttemptNotification>? _fcmSubscription;
  StreamSubscription<NotificationNavigationTarget>? _tapSubscription;
  final Set<String> _notifiedAttemptIds = {};

  NotificationsCubit({
    required this.notificationsRepository,
    this.examsRepository,
  }) : super(const NotificationsState()) {
    _startListening();
  }

  void _startListening() {
    _fcmSubscription = notificationsRepository.onForegroundFcmNotification.listen(
      _handleIncomingNotification,
      onError: (_) {},
    );
    _tapSubscription = notificationsRepository.onNotificationTapped.listen(
      _handleNotificationTap,
      onError: (_) {},
    );
  }

  Future<void> initialize() async {
    await notificationsRepository.initialize();
    await refreshPermissionStatus();
    final initialTarget =
        await notificationsRepository.getInitialNavigationTarget();
    if (initialTarget != null && !isClosed) {
      emit(state.copyWith(pendingNavigation: initialTarget));
    }
  }

  Future<void> refreshPermissionStatus() async {
    final granted = await notificationsRepository.isPermissionGranted();
    if (isClosed) return;
    emit(state.copyWith(
      permissionStatus: granted
          ? NotificationPermissionStatus.granted
          : NotificationPermissionStatus.denied,
    ));
  }

  Future<void> requestPermission() async {
    final granted = await notificationsRepository.requestPermission();
    if (isClosed) return;
    emit(state.copyWith(
      permissionStatus: granted
          ? NotificationPermissionStatus.granted
          : NotificationPermissionStatus.denied,
    ));
  }

  Future<void> openNotificationSettings() async {
    await notificationsRepository.openNotificationSettings();
  }

  Future<void> _handleIncomingNotification(
    AttemptNotification notification,
  ) async {
    if (notification.status != 'finished' && notification.status != 'timeout') {
      return;
    }
    if (!_notifiedAttemptIds.add(notification.attemptId)) return;

    final enriched = await _enrichNotification(notification);
    if (isClosed) return;

    _emitNotification(enriched);
    await notificationsRepository.showCompletionNotification(enriched);
  }

  Future<AttemptNotification> _enrichNotification(
    AttemptNotification notification,
  ) async {
    if (examsRepository == null) return notification;
    if (notification.examTitle.isNotEmpty && notification.totalQuestions > 0) {
      return notification;
    }

    var examTitle = notification.examTitle;
    var totalQuestions = notification.totalQuestions;

    try {
      if (examTitle.isEmpty) {
        final exam = await examsRepository!.getExamById(notification.examId);
        examTitle = exam?.title ?? '';
      }
      if (totalQuestions == 0) {
        final questions =
            await examsRepository!.getQuestionsForExam(notification.examId);
        totalQuestions = questions.length;
      }
    } catch (_) {
      // Non-fatal: deliver notification with available fields
    }

    return notification.copyWith(
      examTitle: examTitle,
      totalQuestions: totalQuestions,
    );
  }

  void _emitNotification(AttemptNotification notification) {
    final updatedHistory = [notification, ...state.history];
    emit(state.copyWith(
      latestNotification: notification,
      history: updatedHistory,
      unreadCount: state.unreadCount + 1,
    ));
  }

  void _handleNotificationTap(NotificationNavigationTarget target) {
    if (isClosed) return;
    emit(state.copyWith(pendingNavigation: target));
  }

  void openNotification(AttemptNotification notification) {
    emit(state.copyWith(
      clear: true,
      pendingNavigation: notification.navigationTarget,
    ));
  }

  void clearPendingNavigation() {
    emit(state.copyWith(clearPendingNavigation: true));
  }

  void markAllRead() {
    emit(state.copyWith(unreadCount: 0));
  }

  void dismiss() {
    emit(state.copyWith(clear: true));
  }

  @override
  Future<void> close() async {
    await _fcmSubscription?.cancel();
    await _tapSubscription?.cancel();
    return super.close();
  }
}
