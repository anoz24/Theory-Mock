import 'package:bloc_test/bloc_test.dart';
import 'package:candidate/data/models/attempt_model.dart';
import 'package:candidate/data/models/exam_model.dart';
import 'package:candidate/data/models/question_model.dart';
import 'package:candidate/data/repositories/exams_repository.dart';
import 'package:candidate/data/repositories/notifications_repository.dart';
import 'package:candidate/features/exam_session/cubit/exam_session_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockExamsRepository extends Mock implements ExamsRepository {}

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

void main() {
  late MockExamsRepository mockExamsRepository;

  const sampleQuestion1 = QuestionModel(
    id: 'q_1',
    text: 'Red octagonal signs mean stop.',
    correctAnswer: true,
    order: 0,
  );

  const sampleQuestion2 = QuestionModel(
    id: 'q_2',
    text: 'A flashing yellow light means come to a complete stop.',
    correctAnswer: false,
    order: 1,
  );

  final sampleAttempt = AttemptModel(
    id: 'exam_1_uid_1',
    examId: 'exam_1',
    candidateId: 'uid_1',
    candidateName: 'Candidate One',
    status: 'active',
    startedAt: DateTime.now(),
    endsAt: DateTime.now().add(const Duration(minutes: 30)),
    currentIndex: 0,
    answers: const {},
  );

  setUp(() {
    mockExamsRepository = MockExamsRepository();
  });

  group('NotificationsRepository.buildFcmPayload', () {
    test('builds formatted topic payload for examiners', () {
      final payload = NotificationsRepository.buildFcmPayload(
        attemptId: 'exam_1_uid_1',
        examId: 'exam_1',
        examTitle: 'Road Signs Mock',
        candidateId: 'uid_1',
        candidateName: 'Candidate One',
        score: 2,
        totalQuestions: 2,
        durationSec: 185,
        status: 'finished',
      );

      final message = payload['message'] as Map<String, dynamic>;
      expect(message['topic'], equals('examiners'));
      expect(
        message['notification'],
        equals({
          'title': 'Candidate One finished Road Signs Mock',
          'body': 'Score: 2/2 • Time taken: 3m 5s',
        }),
      );
      expect(
        message['data'],
        equals({
          'type': 'exam_finished',
          'attemptId': 'exam_1_uid_1',
          'examId': 'exam_1',
          'candidateId': 'uid_1',
          'candidateName': 'Candidate One',
          'examTitle': 'Road Signs Mock',
          'score': '2',
          'totalQuestions': '2',
          'durationSec': '185',
          'status': 'finished',
        }),
      );
    });
  });

  group('ExamSessionCubit', () {
    test('initial state has correct default values', () {
      final cubit = ExamSessionCubit(examsRepository: mockExamsRepository);
      expect(cubit.state, equals(const ExamSessionState()));
      expect(cubit.state.status, equals(ExamSessionStatus.initial));
    });

    blocTest<ExamSessionCubit, ExamSessionState>(
      'loads questions and starts session with initial attempt',
      build: () {
        when(() => mockExamsRepository.getQuestionsForExam('exam_1'))
            .thenAnswer((_) async => [sampleQuestion1, sampleQuestion2]);
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      act: (cubit) => cubit.initSession(
        examId: 'exam_1',
        uid: 'uid_1',
        initialAttempt: sampleAttempt,
      ),
      expect: () => [
        const ExamSessionState(
          status: ExamSessionStatus.loading,
          examId: 'exam_1',
          uid: 'uid_1',
        ),
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.active)
            .having((s) => s.questions.length, 'questions.length', 2)
            .having((s) => s.currentIndex, 'currentIndex', 0),
      ],
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'updates answer and writes progress to repository',
      build: () {
        when(() => mockExamsRepository.updateAttemptProgress(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              answers: any(named: 'answers'),
              currentIndex: any(named: 'currentIndex'),
            )).thenAnswer((_) async {});
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      seed: () => const ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        questions: [sampleQuestion1, sampleQuestion2],
        currentIndex: 0,
      ),
      act: (cubit) => cubit.selectAnswer(
        questionId: 'q_1',
        answer: true,
      ),
      expect: () => [
        isA<ExamSessionState>().having(
          (s) => s.answers['q_1'],
          'answers[q_1]',
          true,
        ),
      ],
      verify: (_) {
        verify(() => mockExamsRepository.updateAttemptProgress(
              examId: 'exam_1',
              uid: 'uid_1',
              answers: {'q_1': true},
              currentIndex: 0,
            )).called(1);
      },
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'navigates question palette index with goToQuestion, nextQuestion, and previousQuestion',
      build: () {
        when(() => mockExamsRepository.updateAttemptProgress(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              answers: any(named: 'answers'),
              currentIndex: any(named: 'currentIndex'),
            )).thenAnswer((_) async {});
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      seed: () => const ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        questions: [sampleQuestion1, sampleQuestion2],
        currentIndex: 0,
      ),
      act: (cubit) async {
        await cubit.nextQuestion();
        await cubit.previousQuestion();
        await cubit.goToQuestion(1);
      },
      expect: () => [
        isA<ExamSessionState>().having((s) => s.currentIndex, 'currentIndex', 1),
        isA<ExamSessionState>().having((s) => s.currentIndex, 'currentIndex', 0),
        isA<ExamSessionState>().having((s) => s.currentIndex, 'currentIndex', 1),
      ],
      verify: (_) {
        verify(() => mockExamsRepository.updateAttemptProgress(
              examId: 'exam_1',
              uid: 'uid_1',
              answers: const {},
              currentIndex: 1,
            )).called(2);
        verify(() => mockExamsRepository.updateAttemptProgress(
              examId: 'exam_1',
              uid: 'uid_1',
              answers: const {},
              currentIndex: 0,
            )).called(1);
      },
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'computes score and marks finished on finishExam',
      build: () {
        when(() => mockExamsRepository.finishAttempt(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              score: any(named: 'score'),
              durationSec: any(named: 'durationSec'),
            )).thenAnswer((_) async {});
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      seed: () => const ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        questions: [sampleQuestion1, sampleQuestion2],
        answers: {
          'q_1': true, // correct (+1)
          'q_2': true, // incorrect, key is false (0)
        },
        remainingSeconds: 1500,
        totalDurationSeconds: 1800,
      ),
      act: (cubit) => cubit.finishExam(),
      expect: () => [
        isA<ExamSessionState>().having(
          (s) => s.status,
          'status',
          ExamSessionStatus.submitting,
        ),
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.finished)
            .having((s) => s.score, 'score', 1),
      ],
      verify: (_) {
        verify(() => mockExamsRepository.finishAttempt(
              examId: 'exam_1',
              uid: 'uid_1',
              score: 1,
              durationSec: 300,
            )).called(1);
      },
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'marks quit with score 0 on quitExam',
      build: () {
        when(() => mockExamsRepository.quitAttempt(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              durationSec: any(named: 'durationSec'),
            )).thenAnswer((_) async {});
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      seed: () => const ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        questions: [sampleQuestion1, sampleQuestion2],
        answers: {'q_1': true},
        remainingSeconds: 1200,
        totalDurationSeconds: 1800,
      ),
      act: (cubit) => cubit.quitExam(),
      expect: () => [
        isA<ExamSessionState>().having(
          (s) => s.status,
          'status',
          ExamSessionStatus.submitting,
        ),
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.quit)
            .having((s) => s.score, 'score', 0),
      ],
      verify: (_) {
        verify(() => mockExamsRepository.quitAttempt(
              examId: 'exam_1',
              uid: 'uid_1',
              durationSec: 600,
            )).called(1);
      },
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'handles time expired and sets timeout status',
      build: () {
        when(() => mockExamsRepository.timeoutAttempt(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              score: any(named: 'score'),
              durationSec: any(named: 'durationSec'),
            )).thenAnswer((_) async {});
        return ExamSessionCubit(examsRepository: mockExamsRepository);
      },
      seed: () => const ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        questions: [sampleQuestion1, sampleQuestion2],
        answers: {
          'q_1': true, // correct
          'q_2': false, // correct
        },
        remainingSeconds: 0,
        totalDurationSeconds: 1800,
      ),
      act: (cubit) => cubit.handleTimeExpired(),
      expect: () => [
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.submitting)
            .having((s) => s.remainingSeconds, 'remainingSeconds', 0),
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.timeout)
            .having((s) => s.score, 'score', 2),
      ],
      verify: (_) {
        verify(() => mockExamsRepository.timeoutAttempt(
              examId: 'exam_1',
              uid: 'uid_1',
              score: 2,
              durationSec: 1800,
            )).called(1);
      },
    );

    blocTest<ExamSessionCubit, ExamSessionState>(
      'sends FCM completion notification when finishExam succeeds',
      build: () {
        final mockNotifications = MockNotificationsRepository();
        when(() => mockExamsRepository.finishAttempt(
              examId: any(named: 'examId'),
              uid: any(named: 'uid'),
              score: any(named: 'score'),
              durationSec: any(named: 'durationSec'),
            )).thenAnswer((_) async {});
        when(() => mockExamsRepository.getExam('exam_1')).thenAnswer(
          (_) => Stream.value(
            ExamModel(
              id: 'exam_1',
              categoryId: 'cat_1',
              title: 'Highway Code',
              date: DateTime(2026, 11, 8, 14, 0),
              durationMin: 30,
            ),
          ),
        );
        when(() => mockNotifications.sendExamCompletedNotification(
              attemptId: any(named: 'attemptId'),
              examId: any(named: 'examId'),
              examTitle: any(named: 'examTitle'),
              candidateId: any(named: 'candidateId'),
              candidateName: any(named: 'candidateName'),
              score: any(named: 'score'),
              totalQuestions: any(named: 'totalQuestions'),
              durationSec: any(named: 'durationSec'),
              status: any(named: 'status'),
            )).thenAnswer((_) async {});

        return ExamSessionCubit(
          examsRepository: mockExamsRepository,
          notificationsRepository: mockNotifications,
        );
      },
      seed: () => ExamSessionState(
        status: ExamSessionStatus.active,
        examId: 'exam_1',
        uid: 'uid_1',
        attempt: sampleAttempt,
        questions: const [sampleQuestion1, sampleQuestion2],
        answers: const {'q_1': true, 'q_2': false},
        remainingSeconds: 1500,
        totalDurationSeconds: 1800,
      ),
      act: (cubit) => cubit.finishExam(),
      expect: () => [
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.submitting),
        isA<ExamSessionState>()
            .having((s) => s.status, 'status', ExamSessionStatus.finished)
            .having((s) => s.score, 'score', 2),
      ],
      verify: (cubit) {
        verify(() => cubit.notificationsRepository!.sendExamCompletedNotification(
              attemptId: 'exam_1_uid_1',
              examId: 'exam_1',
              examTitle: 'Highway Code',
              candidateId: 'uid_1',
              candidateName: 'Candidate One',
              score: 2,
              totalQuestions: 2,
              durationSec: 300,
              status: 'finished',
            )).called(1);
      },
    );
  });
}
