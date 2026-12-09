import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:examiner/data/models/exam_model.dart';
import 'package:examiner/data/models/question_model.dart';
import 'package:examiner/data/repositories/exams_repository.dart';
import 'package:examiner/data/repositories/notifications_repository.dart';
import 'package:examiner/features/notifications/cubit/notifications_cubit.dart';
import 'package:examiner/features/notifications/cubit/notifications_state.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockExamsRepository extends Mock implements ExamsRepository {}

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class FakeAttemptNotification extends Fake implements AttemptNotification {}

void main() {
  late MockExamsRepository mockExamsRepository;
  late MockNotificationsRepository mockNotificationsRepository;
  late StreamController<AttemptNotification> fcmController;
  late StreamController<NotificationNavigationTarget> tapController;

  final sampleExam = ExamModel(
    id: 'exam_1',
    categoryId: 'cat_1',
    title: 'Highway Code Mock',
    date: DateTime(2026, 11, 8, 10, 0),
    durationMin: 30,
  );

  const sampleQuestions = [
    QuestionModel(
      id: 'q_1',
      text: 'Question 1',
      correctAnswer: true,
      order: 0,
    ),
    QuestionModel(
      id: 'q_2',
      text: 'Question 2',
      correctAnswer: false,
      order: 1,
    ),
  ];

  setUpAll(() {
    registerFallbackValue(FakeAttemptNotification());
  });

  setUp(() {
    mockExamsRepository = MockExamsRepository();
    mockNotificationsRepository = MockNotificationsRepository();

    fcmController = StreamController<AttemptNotification>.broadcast();
    tapController = StreamController<NotificationNavigationTarget>.broadcast();

    when(() => mockNotificationsRepository.onForegroundFcmNotification)
        .thenAnswer((_) => fcmController.stream);
    when(() => mockNotificationsRepository.onNotificationTapped)
        .thenAnswer((_) => tapController.stream);
    when(() => mockNotificationsRepository.initialize())
        .thenAnswer((_) async {});
    when(() => mockNotificationsRepository.isPermissionGranted())
        .thenAnswer((_) async => true);
    when(() => mockNotificationsRepository.requestPermission())
        .thenAnswer((_) async => true);
    when(() => mockNotificationsRepository.openNotificationSettings())
        .thenAnswer((_) async {});
    when(() => mockNotificationsRepository.getInitialNavigationTarget())
        .thenAnswer((_) async => null);
    when(() => mockNotificationsRepository.showCompletionNotification(any()))
        .thenAnswer((_) async {});

    when(() => mockExamsRepository.getExamById('exam_1'))
        .thenAnswer((_) async => sampleExam);
    when(() => mockExamsRepository.getQuestionsForExam('exam_1'))
        .thenAnswer((_) async => sampleQuestions);
  });

  tearDown(() async {
    await fcmController.close();
    await tapController.close();
  });

  group('NotificationNavigationTarget', () {
    test('toJson and fromJson round-trip preserves payload', () {
      const target = NotificationNavigationTarget(
        examId: 'exam_1',
        attemptId: 'exam_1_user_1',
        candidateId: 'user_1',
        examTitle: 'Highway Code Mock',
      );

      final parsed = NotificationNavigationTarget.fromJson(target.toJson());
      expect(parsed, equals(target));
    });

    test('fromDataMap derives attemptId from examId and candidateId when omitted', () {
      final parsed = NotificationNavigationTarget.fromDataMap({
        'examId': 'exam_1',
        'candidateId': 'user_1',
      });

      expect(
        parsed,
        equals(const NotificationNavigationTarget(
          examId: 'exam_1',
          attemptId: 'exam_1_user_1',
          candidateId: 'user_1',
        )),
      );
    });
  });

  group('NotificationsRepository.parseRemoteMessage', () {
    test('parses stringified FCM data payload into AttemptNotification', () {
      const message = RemoteMessage(
        data: {
          'type': 'exam_finished',
          'attemptId': 'exam_1_user_1',
          'examId': 'exam_1',
          'candidateId': 'user_1',
          'candidateName': 'Jane Doe',
          'examTitle': 'Highway Code Mock',
          'score': '2',
          'totalQuestions': '2',
          'durationSec': '185',
          'status': 'finished',
        },
      );

      final notification = NotificationsRepository.parseRemoteMessage(message);
      expect(notification, isNotNull);
      expect(notification!.attemptId, equals('exam_1_user_1'));
      expect(notification.title, equals('Jane Doe finished Highway Code Mock'));
      expect(notification.body, equals('Score: 2/2 • Time taken: 3m 5s'));
      expect(
        notification.navigationTarget,
        equals(const NotificationNavigationTarget(
          examId: 'exam_1',
          attemptId: 'exam_1_user_1',
          candidateId: 'user_1',
          examTitle: 'Highway Code Mock',
        )),
      );
    });
  });

  group('NotificationsCubit', () {
    test('initial state has null latestNotification and empty history', () {
      final cubit = NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
      );
      expect(cubit.state.latestNotification, isNull);
      expect(cubit.state.history, isEmpty);
      expect(cubit.state.unreadCount, equals(0));
      expect(cubit.state.pendingNavigation, isNull);
      cubit.close();
    });

    blocTest<NotificationsCubit, NotificationsState>(
      'enriches partial foreground FCM notification and shows local heads-up notification',
      build: () => NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
        examsRepository: mockExamsRepository,
      ),
      act: (cubit) async {
        fcmController.add(AttemptNotification(
          attemptId: 'exam_1_user_1',
          examId: 'exam_1',
          candidateId: 'user_1',
          candidateName: 'Jane Doe',
          score: 2,
          durationSec: 185,
          status: 'finished',
          timestamp: DateTime(2026, 11, 8, 10, 15),
        ));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        isA<NotificationsState>()
            .having(
              (s) => s.latestNotification?.title,
              'title',
              'Jane Doe finished Highway Code Mock',
            )
            .having(
              (s) => s.latestNotification?.body,
              'body',
              'Score: 2/2 • Time taken: 3m 5s',
            )
            .having(
              (s) => s.latestNotification?.attemptId,
              'attemptId',
              'exam_1_user_1',
            )
            .having((s) => s.history.length, 'history.length', 1)
            .having((s) => s.unreadCount, 'unreadCount', 1),
      ],
      verify: (_) {
        verify(() => mockNotificationsRepository.showCompletionNotification(
              any(),
            )).called(1);
      },
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'deduplicates identical attemptId arriving multiple times from FCM',
      build: () => NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
        examsRepository: mockExamsRepository,
      ),
      act: (cubit) async {
        final fcmNotification = AttemptNotification(
          attemptId: 'exam_1_user_1',
          examId: 'exam_1',
          examTitle: 'Highway Code Mock',
          candidateId: 'user_1',
          candidateName: 'Jane Doe',
          score: 2,
          totalQuestions: 2,
          durationSec: 185,
          status: 'finished',
          timestamp: DateTime(2026, 11, 8, 10, 15),
        );
        fcmController.add(fcmNotification);
        await Future<void>.delayed(Duration.zero);
        fcmController.add(fcmNotification);
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => [
        isA<NotificationsState>().having((s) => s.history.length, 'history', 1),
      ],
      verify: (_) {
        verify(() => mockNotificationsRepository.showCompletionNotification(
              any(),
            )).called(1);
      },
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'emits pendingNavigation when initialize finds a terminated-launch target',
      build: () {
        when(() => mockNotificationsRepository.getInitialNavigationTarget())
            .thenAnswer(
          (_) async => const NotificationNavigationTarget(
            examId: 'exam_1',
            attemptId: 'exam_1_user_1',
            candidateId: 'user_1',
            examTitle: 'Highway Code Mock',
          ),
        );
        return NotificationsCubit(
          notificationsRepository: mockNotificationsRepository,
          examsRepository: mockExamsRepository,
        );
      },
      act: (cubit) => cubit.initialize(),
      expect: () => [
        const NotificationsState(
          permissionStatus: NotificationPermissionStatus.granted,
        ),
        const NotificationsState(
          permissionStatus: NotificationPermissionStatus.granted,
          pendingNavigation: NotificationNavigationTarget(
            examId: 'exam_1',
            attemptId: 'exam_1_user_1',
            candidateId: 'user_1',
            examTitle: 'Highway Code Mock',
          ),
        ),
      ],
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'initialize emits denied when notification permission is not granted',
      build: () {
        when(() => mockNotificationsRepository.isPermissionGranted())
            .thenAnswer((_) async => false);
        return NotificationsCubit(
          notificationsRepository: mockNotificationsRepository,
        );
      },
      act: (cubit) => cubit.initialize(),
      expect: () => [
        const NotificationsState(
          permissionStatus: NotificationPermissionStatus.denied,
        ),
      ],
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'requestPermission updates permissionStatus from denied to granted',
      build: () {
        when(() => mockNotificationsRepository.requestPermission())
            .thenAnswer((_) async => true);
        return NotificationsCubit(
          notificationsRepository: mockNotificationsRepository,
        );
      },
      seed: () => const NotificationsState(
        permissionStatus: NotificationPermissionStatus.denied,
      ),
      act: (cubit) => cubit.requestPermission(),
      expect: () => [
        const NotificationsState(
          permissionStatus: NotificationPermissionStatus.granted,
        ),
      ],
      verify: (_) {
        verify(() => mockNotificationsRepository.requestPermission()).called(1);
      },
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'openNotificationSettings delegates to repository',
      build: () => NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
      ),
      act: (cubit) => cubit.openNotificationSettings(),
      verify: (_) {
        verify(() => mockNotificationsRepository.openNotificationSettings())
            .called(1);
      },
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'emits pendingNavigation when a notification is tapped',
      build: () => NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
      ),
      act: (cubit) {
        tapController.add(const NotificationNavigationTarget(
          examId: 'exam_1',
          attemptId: 'exam_1_user_1',
          candidateId: 'user_1',
        ));
      },
      expect: () => [
        const NotificationsState(
          pendingNavigation: NotificationNavigationTarget(
            examId: 'exam_1',
            attemptId: 'exam_1_user_1',
            candidateId: 'user_1',
          ),
        ),
      ],
    );

    blocTest<NotificationsCubit, NotificationsState>(
      'openNotification, clearPendingNavigation, markAllRead, and dismiss update state cleanly',
      build: () => NotificationsCubit(
        notificationsRepository: mockNotificationsRepository,
      ),
      seed: () => NotificationsState(
        latestNotification: AttemptNotification(
          attemptId: 'exam_1_user_1',
          examId: 'exam_1',
          examTitle: 'Highway Code Mock',
          candidateId: 'user_1',
          candidateName: 'Jane Doe',
          score: 2,
          totalQuestions: 2,
          durationSec: 185,
          status: 'finished',
          timestamp: DateTime(2026, 11, 8, 10, 15),
        ),
        unreadCount: 1,
      ),
      act: (cubit) {
        cubit.markAllRead();
        cubit.openNotification(cubit.state.latestNotification!);
        cubit.clearPendingNavigation();
        cubit.dismiss();
      },
      expect: () => [
        isA<NotificationsState>().having((s) => s.unreadCount, 'unreadCount', 0),
        isA<NotificationsState>()
            .having((s) => s.latestNotification, 'latestNotification', isNull)
            .having(
              (s) => s.pendingNavigation?.attemptId,
              'pendingNavigation.attemptId',
              'exam_1_user_1',
            ),
        const NotificationsState(unreadCount: 0),
      ],
    );
  });
}
