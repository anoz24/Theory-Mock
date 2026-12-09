import 'package:bloc_test/bloc_test.dart';
import 'package:examiner/data/models/attempt_model.dart';
import 'package:examiner/data/models/exam_model.dart';
import 'package:examiner/data/models/question_model.dart';
import 'package:examiner/data/repositories/attempts_repository.dart';
import 'package:examiner/data/repositories/exams_repository.dart';
import 'package:examiner/features/results/cubit/results_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAttemptsRepository extends Mock implements AttemptsRepository {}

class MockExamsRepository extends Mock implements ExamsRepository {}

void main() {
  late MockAttemptsRepository mockAttemptsRepository;
  late MockExamsRepository mockExamsRepository;

  final sampleExam = ExamModel(
    id: 'exam_1',
    categoryId: 'cat_1',
    title: 'Road Rules Mock',
    date: DateTime(2026, 11, 8, 10, 0),
    durationMin: 30,
  );

  const sampleQuestion = QuestionModel(
    id: 'q_1',
    text: 'Stop signs are octagonal.',
    correctAnswer: true,
    order: 0,
  );

  final sampleAttempt = AttemptModel(
    id: 'exam_1_user_1',
    examId: 'exam_1',
    candidateId: 'user_1',
    candidateName: 'Jane Smith',
    status: 'finished',
    startedAt: DateTime(2026, 11, 8, 10, 0),
    endsAt: DateTime(2026, 11, 8, 10, 15),
    answers: const {'q_1': true},
    score: 8,
    durationSec: 900,
  );

  setUp(() {
    mockAttemptsRepository = MockAttemptsRepository();
    mockExamsRepository = MockExamsRepository();
  });

  group('ResultsCubit', () {
    test('initial state is correct', () {
      final cubit = ResultsCubit(attemptsRepository: mockAttemptsRepository);
      expect(cubit.state, equals(const ResultsState()));
    });

    test('initialAttemptId sets selectedAttemptId in initial state', () {
      final cubit = ResultsCubit(
        attemptsRepository: mockAttemptsRepository,
        initialAttemptId: 'exam_1_user_1',
      );
      expect(cubit.state.selectedAttemptId, equals('exam_1_user_1'));
    });

    blocTest<ResultsCubit, ResultsState>(
      'emits [loading, success] with finished attempts when stream succeeds',
      build: () {
        when(() => mockAttemptsRepository.getFinishedAttempts('exam_1'))
            .thenAnswer((_) => Stream.value([sampleAttempt]));
        return ResultsCubit(attemptsRepository: mockAttemptsRepository);
      },
      act: (cubit) => cubit.loadResults('exam_1'),
      expect: () => [
        const ResultsState(status: ResultsStatus.loading),
        ResultsState(
          status: ResultsStatus.success,
          attempts: [sampleAttempt],
        ),
      ],
    );

    blocTest<ResultsCubit, ResultsState>(
      'loads exam title and questions when examsRepository is provided',
      build: () {
        when(() => mockExamsRepository.getExamById('exam_1'))
            .thenAnswer((_) async => sampleExam);
        when(() => mockExamsRepository.getQuestionsForExam('exam_1'))
            .thenAnswer((_) async => [sampleQuestion]);
        when(() => mockAttemptsRepository.getFinishedAttempts('exam_1'))
            .thenAnswer((_) => Stream.value([sampleAttempt]));
        return ResultsCubit(
          attemptsRepository: mockAttemptsRepository,
          examsRepository: mockExamsRepository,
          initialAttemptId: 'exam_1_user_1',
        );
      },
      act: (cubit) => cubit.loadResults('exam_1'),
      expect: () => [
        const ResultsState(
          status: ResultsStatus.loading,
          selectedAttemptId: 'exam_1_user_1',
        ),
        const ResultsState(
          status: ResultsStatus.loading,
          examTitle: 'Road Rules Mock',
          questions: [sampleQuestion],
          selectedAttemptId: 'exam_1_user_1',
        ),
        ResultsState(
          status: ResultsStatus.success,
          examTitle: 'Road Rules Mock',
          questions: const [sampleQuestion],
          attempts: [sampleAttempt],
          selectedAttemptId: 'exam_1_user_1',
        ),
      ],
    );

    blocTest<ResultsCubit, ResultsState>(
      'emits [loading, failure] when stream throws',
      build: () {
        when(() => mockAttemptsRepository.getFinishedAttempts('exam_1'))
            .thenAnswer((_) => Stream.error(Exception('Firestore error')));
        return ResultsCubit(attemptsRepository: mockAttemptsRepository);
      },
      act: (cubit) => cubit.loadResults('exam_1'),
      expect: () => [
        const ResultsState(status: ResultsStatus.loading),
        isA<ResultsState>()
            .having((s) => s.status, 'status', ResultsStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage',
                contains('Firestore error')),
      ],
    );

    blocTest<ResultsCubit, ResultsState>(
      'selectAttempt toggles selectedAttemptId',
      build: () => ResultsCubit(attemptsRepository: mockAttemptsRepository),
      act: (cubit) {
        cubit.selectAttempt('exam_1_user_1');
        cubit.selectAttempt('exam_1_user_1');
      },
      expect: () => [
        const ResultsState(selectedAttemptId: 'exam_1_user_1'),
        const ResultsState(selectedAttemptId: null),
      ],
    );
  });
}
