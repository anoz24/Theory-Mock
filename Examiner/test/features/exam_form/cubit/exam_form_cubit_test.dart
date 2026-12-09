import 'package:bloc_test/bloc_test.dart';
import 'package:examiner/data/models/exam_model.dart';
import 'package:examiner/data/models/question_model.dart';
import 'package:examiner/data/repositories/exams_repository.dart';
import 'package:examiner/features/exam_form/cubit/exam_form_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockExamsRepository extends Mock implements ExamsRepository {}

class FakeExamModel extends Fake implements ExamModel {}

void main() {
  late MockExamsRepository mockRepository;
  final fixedDate = DateTime(2026, 12, 1, 10, 0);

  setUpAll(() {
    registerFallbackValue(FakeExamModel());
    registerFallbackValue(<QuestionModel>[]);
  });

  setUp(() {
    mockRepository = MockExamsRepository();
  });

  group('ExamFormCubit', () {
    test('initial state has default question and values', () {
      final cubit = ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      );

      expect(cubit.state.categoryId, equals('cat_1'));
      expect(cubit.state.date, equals(fixedDate));
      expect(cubit.state.durationMin, equals(30));
      expect(cubit.state.showScore, isTrue);
      expect(cubit.state.questions.length, equals(1));
      expect(cubit.state.status, equals(ExamFormStatus.initial));
    });

    blocTest<ExamFormCubit, ExamFormState>(
      'updates title when updateTitle is called',
      build: () => ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      ),
      act: (cubit) => cubit.updateTitle('Mock Exam 1'),
      expect: () => [
        isA<ExamFormState>().having((s) => s.title, 'title', 'Mock Exam 1'),
      ],
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'adds and removes questions properly',
      build: () => ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      ),
      act: (cubit) {
        cubit.addQuestion();
        cubit.removeQuestion(0);
      },
      expect: () => [
        isA<ExamFormState>()
            .having((s) => s.questions.length, 'questions.length', 2),
        isA<ExamFormState>()
            .having((s) => s.questions.length, 'questions.length', 1),
      ],
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'updates question text and answer',
      build: () => ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      ),
      act: (cubit) {
        cubit.updateQuestionText(
          index: 0,
          text: 'Red lights mean stop.',
        );
        cubit.updateQuestionAnswer(
          index: 0,
          correctAnswer: false,
        );
      },
      expect: () => [
        isA<ExamFormState>().having(
          (s) => s.questions[0].text,
          'questions[0].text',
          'Red lights mean stop.',
        ),
        isA<ExamFormState>().having(
          (s) => s.questions[0].correctAnswer,
          'questions[0].correctAnswer',
          false,
        ),
      ],
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'fails submission when title is empty',
      build: () => ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      ),
      act: (cubit) => cubit.submitForm(),
      expect: () => [
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage',
                'Exam title is required'),
      ],
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'fails submission when question text is empty',
      build: () => ExamFormCubit(
        examsRepository: mockRepository,
        categoryId: 'cat_1',
        initialDate: fixedDate,
      ),
      seed: () => ExamFormState(
        categoryId: 'cat_1',
        title: 'Valid Title',
        date: fixedDate,
        questions: const [
          QuestionDraft(id: '1', text: '   ', correctAnswer: true),
        ],
      ),
      act: (cubit) => cubit.submitForm(),
      expect: () => [
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage',
                'Question 1 cannot be empty'),
      ],
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'submits successfully when form is valid',
      build: () {
        when(() => mockRepository.createExam(
              exam: any(named: 'exam'),
              questions: any(named: 'questions'),
            )).thenAnswer((_) async => 'exam_new_id');
        return ExamFormCubit(
          examsRepository: mockRepository,
          categoryId: 'cat_1',
          initialDate: fixedDate,
        );
      },
      seed: () => ExamFormState(
        categoryId: 'cat_1',
        title: 'Road Signs Final',
        date: fixedDate,
        durationMin: 45,
        showScore: true,
        questions: const [
          QuestionDraft(
            id: '1',
            text: 'Stop signs are octagonal.',
            correctAnswer: true,
          ),
        ],
      ),
      act: (cubit) => cubit.submitForm(),
      expect: () => [
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.submitting),
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.success),
      ],
      verify: (_) {
        verify(() => mockRepository.createExam(
              exam: any(named: 'exam'),
              questions: any(named: 'questions'),
            )).called(1);
      },
    );

    blocTest<ExamFormCubit, ExamFormState>(
      'emits failure when repository throws during submission',
      build: () {
        when(() => mockRepository.createExam(
              exam: any(named: 'exam'),
              questions: any(named: 'questions'),
            )).thenThrow(Exception('Firestore write failed'));
        return ExamFormCubit(
          examsRepository: mockRepository,
          categoryId: 'cat_1',
          initialDate: fixedDate,
        );
      },
      seed: () => ExamFormState(
        categoryId: 'cat_1',
        title: 'Road Signs Final',
        date: fixedDate,
        questions: const [
          QuestionDraft(
            id: '1',
            text: 'Stop signs are octagonal.',
            correctAnswer: true,
          ),
        ],
      ),
      act: (cubit) => cubit.submitForm(),
      expect: () => [
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.submitting),
        isA<ExamFormState>()
            .having((s) => s.status, 'status', ExamFormStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage',
                contains('Firestore write failed')),
      ],
    );
  });
}
