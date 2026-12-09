import 'package:examiner/core/theme/app_theme.dart';
import 'package:examiner/data/models/attempt_model.dart';
import 'package:examiner/data/models/category_model.dart';
import 'package:examiner/data/models/exam_model.dart';
import 'package:examiner/data/models/question_model.dart';
import 'package:examiner/data/repositories/attempts_repository.dart';
import 'package:examiner/data/repositories/categories_repository.dart';
import 'package:examiner/data/repositories/exams_repository.dart';
import 'package:examiner/features/categories/view/categories_screen.dart';
import 'package:examiner/features/notifications/cubit/notifications_cubit.dart';
import 'package:examiner/features/notifications/cubit/notifications_state.dart';
import 'package:examiner/features/results/view/results_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockCategoriesRepository extends Mock implements CategoriesRepository {}

class MockAttemptsRepository extends Mock implements AttemptsRepository {}

class MockExamsRepository extends Mock implements ExamsRepository {}

class MockNotificationsCubit extends Mock implements NotificationsCubit {}

void main() {
  late MockCategoriesRepository mockCategoriesRepository;
  late MockAttemptsRepository mockAttemptsRepository;
  late MockExamsRepository mockExamsRepository;

  setUp(() {
    mockCategoriesRepository = MockCategoriesRepository();
    mockAttemptsRepository = MockAttemptsRepository();
    mockExamsRepository = MockExamsRepository();
  });

  testWidgets('CategoriesScreen displays empty state when no categories', (WidgetTester tester) async {
    when(() => mockCategoriesRepository.getCategories())
        .thenAnswer((_) => Stream.value([]));

    await tester.pumpWidget(
      RepositoryProvider<CategoriesRepository>.value(
        value: mockCategoriesRepository,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CategoriesScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Exam Categories'), findsOneWidget);
    expect(find.text('No categories yet'), findsOneWidget);
  });

  testWidgets('CategoriesScreen displays category list when categories exist', (WidgetTester tester) async {
    const sampleCategory = CategoryModel(
      id: 'cat_1',
      name: 'Road Signs',
      imageUrl: '',
    );
    when(() => mockCategoriesRepository.getCategories())
        .thenAnswer((_) => Stream.value([sampleCategory]));

    await tester.pumpWidget(
      RepositoryProvider<CategoriesRepository>.value(
        value: mockCategoriesRepository,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CategoriesScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Road Signs'), findsOneWidget);
  });

  testWidgets('ResultsScreen auto-expands initialAttemptId with score and answer breakdown', (WidgetTester tester) async {
    final exam = ExamModel(
      id: 'exam_1',
      categoryId: 'cat_1',
      title: 'Road Rules Mock',
      date: DateTime(2026, 11, 8, 10, 0),
      durationMin: 30,
    );
    const question = QuestionModel(
      id: 'q_1',
      text: 'Stop signs are octagonal.',
      correctAnswer: true,
      order: 0,
    );
    final attempt = AttemptModel(
      id: 'exam_1_user_1',
      examId: 'exam_1',
      candidateId: 'user_1',
      candidateName: 'Jane Doe',
      status: 'finished',
      startedAt: DateTime(2026, 11, 8, 10, 0),
      endsAt: DateTime(2026, 11, 8, 10, 15),
      answers: const {'q_1': true},
      score: 1,
      durationSec: 125,
    );

    when(() => mockExamsRepository.getExamById('exam_1'))
        .thenAnswer((_) async => exam);
    when(() => mockExamsRepository.getQuestionsForExam('exam_1'))
        .thenAnswer((_) async => [question]);
    when(() => mockAttemptsRepository.getFinishedAttempts('exam_1'))
        .thenAnswer((_) => Stream.value([attempt]));

    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AttemptsRepository>.value(
            value: mockAttemptsRepository,
          ),
          RepositoryProvider<ExamsRepository>.value(
            value: mockExamsRepository,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ResultsScreen(
            examId: 'exam_1',
            initialAttemptId: 'exam_1_user_1',
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Results: Road Rules Mock'), findsOneWidget);
    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(find.text('2m 5s'), findsOneWidget);
    expect(find.text('Answer Breakdown'), findsOneWidget);
    expect(find.text('Stop signs are octagonal.'), findsOneWidget);
  });

  testWidgets('CategoriesScreen shows notification permission banner when denied', (WidgetTester tester) async {
    final mockNotificationsCubit = MockNotificationsCubit();
    when(() => mockNotificationsCubit.state).thenReturn(
      const NotificationsState(
        permissionStatus: NotificationPermissionStatus.denied,
      ),
    );
    when(() => mockNotificationsCubit.stream)
        .thenAnswer((_) => const Stream.empty());
    when(() => mockCategoriesRepository.getCategories())
        .thenAnswer((_) => Stream.value([]));

    await tester.pumpWidget(
      RepositoryProvider<CategoriesRepository>.value(
        value: mockCategoriesRepository,
        child: BlocProvider<NotificationsCubit>.value(
          value: mockNotificationsCubit,
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: const CategoriesScreen(),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Notifications are off'), findsOneWidget);
    expect(find.text('Enable'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });
}
