import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../../firebase_options.dart';
import '../models/attempt_notification.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  debugPrint('Handling background FCM message: ${message.messageId}');
}

class NotificationsRepository {
  static const String _channelId = 'exam_completions';
  static const String _channelName = 'Exam Completions';
  static const String _channelDescription =
      'Notifications when candidates finish an exam';
  static const String examinersTopic = 'examiners';
  static const MethodChannel _settingsChannel =
      MethodChannel('com.anoz.examiner/notification_settings');

  final FirebaseMessaging? _messagingOverride;
  final FlutterLocalNotificationsPlugin _localNotifications;

  final _foregroundFcmController =
      StreamController<AttemptNotification>.broadcast();
  final _tapController =
      StreamController<NotificationNavigationTarget>.broadcast();

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;
  bool _initialized = false;

  NotificationsRepository({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
  })  : _messagingOverride = messaging,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin();

  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;

  Stream<AttemptNotification> get onForegroundFcmNotification =>
      _foregroundFcmController.stream;

  Stream<NotificationNavigationTarget> get onNotificationTapped =>
      _tapController.stream;

  static void registerBackgroundHandler() {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings();
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );

      await _localNotifications.initialize(
        initSettings,
        onDidReceiveNotificationResponse: (response) {
          final target =
              NotificationNavigationTarget.fromJson(response.payload);
          if (target != null && !_tapController.isClosed) {
            _tapController.add(target);
          }
        },
      );

      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        await androidPlugin.createNotificationChannel(
          const AndroidNotificationChannel(
            _channelId,
            _channelName,
            description: _channelDescription,
            importance: Importance.high,
          ),
        );
        await androidPlugin.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('Local notifications init skipped: $e');
    }

    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      final token = await _messaging.getToken();
      debugPrint('FCM Token: $token');
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      await _messaging.subscribeToTopic(examinersTopic);

      _onMessageSub = FirebaseMessaging.onMessage.listen((message) {
        final notification = parseRemoteMessage(message);
        if (notification != null && !_foregroundFcmController.isClosed) {
          _foregroundFcmController.add(notification);
        }
      });

      _onMessageOpenedAppSub =
          FirebaseMessaging.onMessageOpenedApp.listen((message) {
        final target = NotificationNavigationTarget.fromDataMap(message.data);
        if (target != null && !_tapController.isClosed) {
          _tapController.add(target);
        }
      });
    } catch (e) {
      debugPrint('FCM init skipped: $e');
    }
  }

  Future<bool> isPermissionGranted() async {
    try {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin != null) {
        return await androidPlugin.areNotificationsEnabled() ?? false;
      }

      final settings = await _messaging.getNotificationSettings();
      return settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;
    } catch (e) {
      debugPrint('Permission check skipped: $e');
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('Android notification permission request skipped: $e');
    }

    try {
      await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('FCM permission request skipped: $e');
    }

    final granted = await isPermissionGranted();
    if (granted) {
      try {
        await _messaging.subscribeToTopic(examinersTopic);
      } catch (e) {
        debugPrint('FCM topic subscription skipped: $e');
      }
    }
    return granted;
  }

  Future<void> openNotificationSettings() async {
    try {
      await _settingsChannel.invokeMethod<void>('openNotificationSettings');
    } catch (e) {
      debugPrint('Open notification settings skipped: $e');
    }
  }

  Future<NotificationNavigationTarget?> getInitialNavigationTarget() async {
    try {
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        final target =
            NotificationNavigationTarget.fromDataMap(initialMessage.data);
        if (target != null) return target;
      }
    } catch (e) {
      debugPrint('FCM getInitialMessage skipped: $e');
    }

    try {
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails != null && launchDetails.didNotificationLaunchApp) {
        final target = NotificationNavigationTarget.fromJson(
          launchDetails.notificationResponse?.payload,
        );
        if (target != null) return target;
      }
    } catch (e) {
      debugPrint('Local notifications launch details skipped: $e');
    }

    return null;
  }

  Future<void> showCompletionNotification(
    AttemptNotification notification,
  ) async {
    try {
      const androidDetails = AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      );
      const darwinDetails = DarwinNotificationDetails();
      const details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      await _localNotifications.show(
        notification.attemptId.hashCode & 0x7FFFFFFF,
        notification.title,
        notification.body,
        details,
        payload: notification.navigationTarget.toJson(),
      );
    } catch (e) {
      debugPrint('Show local notification skipped: $e');
    }
  }

  static AttemptNotification? parseRemoteMessage(RemoteMessage message) {
    final data = message.data;
    final target = NotificationNavigationTarget.fromDataMap(data);
    if (target == null) return null;

    final candidateName = data['candidateName']?.toString().trim();
    final examTitle = data['examTitle']?.toString().trim();
    final score = int.tryParse(data['score']?.toString() ?? '') ?? 0;
    final totalQuestions =
        int.tryParse(data['totalQuestions']?.toString() ?? '') ?? 0;
    final durationSec =
        int.tryParse(data['durationSec']?.toString() ?? '') ?? 0;
    final status = data['status']?.toString().trim();

    return AttemptNotification(
      attemptId: target.attemptId,
      examId: target.examId,
      examTitle: examTitle ?? target.examTitle ?? '',
      candidateId: target.candidateId,
      candidateName: (candidateName == null || candidateName.isEmpty)
          ? 'Candidate'
          : candidateName,
      score: score,
      totalQuestions: totalQuestions,
      durationSec: durationSec,
      status: (status == null || status.isEmpty) ? 'finished' : status,
      timestamp: DateTime.now(),
    );
  }

  Future<void> dispose() async {
    await _onMessageSub?.cancel();
    await _onMessageOpenedAppSub?.cancel();
    await _foregroundFcmController.close();
    await _tapController.close();
  }
}
