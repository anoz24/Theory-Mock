import 'package:bloc_test/bloc_test.dart';
import 'package:examiner/data/models/exam_model.dart';
import 'package:examiner/data/repositories/exams_repository.dart';
import 'package:examiner/features/exams/cubit/exams_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockExamsRepository extends Mock implements ExamsRepository {}

void main() {
  late MockExamsRepository mockRepository;
  final sampleExam = ExamModel(
    id: 'exam_1',
    categoryId: 'cat_1',
    title: 'Basic Driving Theory',
    date: DateTime(2026, 12, 1, 10, 0),
    durationMin: 30,
    showScore: true,
  );

  setUp(() {
    mockRepository = MockExamsRepository();
  });

  group('ExamsCubit', () {
    test('initial state is correct', () {
      final cubit = ExamsCubit(examsRepository: mockRepository);
      expect(cubit.state, equals(const ExamsState()));
    });

    blocTest<ExamsCubit, ExamsState>(
      'emits [loading, success] when loadExams succeeds',
      build: () {
        when(() => mockRepository.getExamsForCategory('cat_1'))
            .thenAnswer((_) => Stream.value([sampleExam]));
        return ExamsCubit(examsRepository: mockRepository);
      },
      act: (cubit) => cubit.loadExams('cat_1'),
      expect: () => [
        const ExamsState(status: ExamsStatus.loading),
        ExamsState(
          status: ExamsStatus.success,
          exams: [sampleExam],
        ),
      ],
    );

    blocTest<ExamsCubit, ExamsState>(
      'emits [loading, failure] when loadExams fails',
      build: () {
        when(() => mockRepository.getExamsForCategory('cat_1'))
            .thenAnswer((_) => Stream.error(Exception('Failed to fetch exams')));
        return ExamsCubit(examsRepository: mockRepository);
      },
      act: (cubit) => cubit.loadExams('cat_1'),
      expect: () => [
        const ExamsState(status: ExamsStatus.loading),
        isA<ExamsState>()
            .having((s) => s.status, 'status', ExamsStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage', contains('Failed to fetch exams')),
      ],
    );

    blocTest<ExamsCubit, ExamsState>(
      'calls deleteExam when deleteExam is invoked',
      build: () {
        when(() => mockRepository.deleteExam('exam_1'))
            .thenAnswer((_) async {});
        return ExamsCubit(examsRepository: mockRepository);
      },
      act: (cubit) => cubit.deleteExam('exam_1'),
      verify: (_) {
        verify(() => mockRepository.deleteExam('exam_1')).called(1);
      },
    );
  });
}
