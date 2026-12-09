import 'package:bloc_test/bloc_test.dart';
import 'package:candidate/data/models/category_model.dart';
import 'package:candidate/data/models/exam_model.dart';
import 'package:candidate/data/repositories/categories_repository.dart';
import 'package:candidate/data/repositories/exams_repository.dart';
import 'package:candidate/features/browse/cubit/browse_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockCategoriesRepository extends Mock implements CategoriesRepository {}

class MockExamsRepository extends Mock implements ExamsRepository {}

void main() {
  late MockCategoriesRepository mockCategoriesRepository;
  late MockExamsRepository mockExamsRepository;

  const sampleCategory = CategoryModel(
    id: 'cat_1',
    name: 'Road Signs',
  );

  final sampleExam = ExamModel(
    id: 'exam_1',
    categoryId: 'cat_1',
    title: 'Theory Test 1',
    date: DateTime(2026, 11, 8, 14, 0),
    durationMin: 30,
  );

  setUp(() {
    mockCategoriesRepository = MockCategoriesRepository();
    mockExamsRepository = MockExamsRepository();
  });

  group('BrowseCubit', () {
    test('initial state is correct', () {
      final cubit = BrowseCubit(
        categoriesRepository: mockCategoriesRepository,
        examsRepository: mockExamsRepository,
      );
      expect(cubit.state, equals(const BrowseState()));
    });

    blocTest<BrowseCubit, BrowseState>(
      'emits categories when loadCategories succeeds',
      build: () {
        when(() => mockCategoriesRepository.getCategories())
            .thenAnswer((_) => Stream.value([sampleCategory]));
        return BrowseCubit(
          categoriesRepository: mockCategoriesRepository,
          examsRepository: mockExamsRepository,
        );
      },
      act: (cubit) => cubit.loadCategories(),
      expect: () => [
        const BrowseState(categoriesStatus: BrowseStatus.loading),
        const BrowseState(
          categoriesStatus: BrowseStatus.success,
          categories: [sampleCategory],
        ),
      ],
    );

    blocTest<BrowseCubit, BrowseState>(
      'emits exams when loadExamsByCategory succeeds',
      build: () {
        when(() => mockExamsRepository.getExamsForCategory(
              'cat_1',
              dateFilter: any(named: 'dateFilter'),
            )).thenAnswer((_) => Stream.value([sampleExam]));
        return BrowseCubit(
          categoriesRepository: mockCategoriesRepository,
          examsRepository: mockExamsRepository,
        );
      },
      act: (cubit) => cubit.loadExamsByCategory('cat_1'),
      expect: () => [
        const BrowseState(
          examsStatus: BrowseStatus.loading,
          selectedCategoryId: 'cat_1',
        ),
        BrowseState(
          examsStatus: BrowseStatus.success,
          selectedCategoryId: 'cat_1',
          exams: [sampleExam],
        ),
      ],
    );

    blocTest<BrowseCubit, BrowseState>(
      'updates filter and reloads exams on filterByDate',
      build: () {
        when(() => mockExamsRepository.getExamsForCategory(
              'cat_1',
              dateFilter: any(named: 'dateFilter'),
            )).thenAnswer((_) => Stream.value([sampleExam]));
        return BrowseCubit(
          categoriesRepository: mockCategoriesRepository,
          examsRepository: mockExamsRepository,
        );
      },
      seed: () => const BrowseState(
        selectedCategoryId: 'cat_1',
        examsStatus: BrowseStatus.success,
      ),
      act: (cubit) => cubit.filterByDate(DateTime(2026, 11, 8)),
      expect: () => [
        BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: DateTime(2026, 11, 8),
          examsStatus: BrowseStatus.success,
        ),
        BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: DateTime(2026, 11, 8),
          examsStatus: BrowseStatus.loading,
        ),
        BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: DateTime(2026, 11, 8),
          examsStatus: BrowseStatus.success,
          exams: [sampleExam],
        ),
      ],
    );

    blocTest<BrowseCubit, BrowseState>(
      'clears date filter and reloads exams on clearDateFilter',
      build: () {
        when(() => mockExamsRepository.getExamsForCategory(
              'cat_1',
              dateFilter: null,
            )).thenAnswer((_) => Stream.value([sampleExam]));
        return BrowseCubit(
          categoriesRepository: mockCategoriesRepository,
          examsRepository: mockExamsRepository,
        );
      },
      seed: () => BrowseState(
        selectedCategoryId: 'cat_1',
        selectedDate: DateTime(2026, 11, 8),
        examsStatus: BrowseStatus.success,
      ),
      act: (cubit) => cubit.clearDateFilter(),
      expect: () => [
        const BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: null,
          examsStatus: BrowseStatus.success,
        ),
        const BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: null,
          examsStatus: BrowseStatus.loading,
        ),
        BrowseState(
          selectedCategoryId: 'cat_1',
          selectedDate: null,
          examsStatus: BrowseStatus.success,
          exams: [sampleExam],
        ),
      ],
    );
  });
}
