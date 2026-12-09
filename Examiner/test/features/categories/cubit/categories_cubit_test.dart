import 'dart:io';
import 'package:bloc_test/bloc_test.dart';
import 'package:examiner/data/models/category_model.dart';
import 'package:examiner/data/repositories/categories_repository.dart';
import 'package:examiner/features/categories/cubit/categories_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockCategoriesRepository extends Mock implements CategoriesRepository {}

class FakeFile extends Fake implements File {}

void main() {
  late MockCategoriesRepository mockRepository;
  const sampleCategory = CategoryModel(
    id: 'cat_1',
    name: 'Road Signs',
    imageUrl: 'https://example.com/signs.jpg',
  );

  setUpAll(() {
    registerFallbackValue(FakeFile());
  });

  setUp(() {
    mockRepository = MockCategoriesRepository();
  });

  group('CategoriesCubit', () {
    test('initial state is correct', () {
      final cubit = CategoriesCubit(categoriesRepository: mockRepository);
      expect(cubit.state, equals(const CategoriesState()));
    });

    blocTest<CategoriesCubit, CategoriesState>(
      'emits [loading, success] when loadCategories succeeds',
      build: () {
        when(() => mockRepository.getCategories())
            .thenAnswer((_) => Stream.value([sampleCategory]));
        return CategoriesCubit(categoriesRepository: mockRepository);
      },
      act: (cubit) => cubit.loadCategories(),
      expect: () => [
        const CategoriesState(status: CategoriesStatus.loading),
        const CategoriesState(
          status: CategoriesStatus.success,
          categories: [sampleCategory],
        ),
      ],
    );

    blocTest<CategoriesCubit, CategoriesState>(
      'emits [loading, failure] when loadCategories fails',
      build: () {
        when(() => mockRepository.getCategories())
            .thenAnswer((_) => Stream.error(Exception('Firestore error')));
        return CategoriesCubit(categoriesRepository: mockRepository);
      },
      act: (cubit) => cubit.loadCategories(),
      expect: () => [
        const CategoriesState(status: CategoriesStatus.loading),
        isA<CategoriesState>()
            .having((s) => s.status, 'status', CategoriesStatus.failure)
            .having((s) => s.errorMessage, 'errorMessage', contains('Firestore error')),
      ],
    );

    blocTest<CategoriesCubit, CategoriesState>(
      'emits [loading, success] when addCategory succeeds',
      build: () {
        when(() => mockRepository.createCategory(
              name: any(named: 'name'),
              imageFile: any(named: 'imageFile'),
            )).thenAnswer((_) async => sampleCategory);
        return CategoriesCubit(categoriesRepository: mockRepository);
      },
      act: (cubit) => cubit.addCategory(
        name: 'Road Signs',
        imageFile: File('dummy_path'),
      ),
      expect: () => [
        const CategoriesState(actionStatus: CategoryActionStatus.loading),
        const CategoriesState(actionStatus: CategoryActionStatus.success),
      ],
    );

    blocTest<CategoriesCubit, CategoriesState>(
      'emits [loading, failure] when addCategory fails',
      build: () {
        when(() => mockRepository.createCategory(
              name: any(named: 'name'),
              imageFile: any(named: 'imageFile'),
            )).thenThrow(Exception('Upload failed'));
        return CategoriesCubit(categoriesRepository: mockRepository);
      },
      act: (cubit) => cubit.addCategory(
        name: 'Road Signs',
        imageFile: File('dummy_path'),
      ),
      expect: () => [
        const CategoriesState(actionStatus: CategoryActionStatus.loading),
        isA<CategoriesState>()
            .having((s) => s.actionStatus, 'actionStatus', CategoryActionStatus.failure)
            .having((s) => s.actionErrorMessage, 'actionErrorMessage', contains('Upload failed')),
      ],
    );

    blocTest<CategoriesCubit, CategoriesState>(
      'calls deleteCategory when deleteCategory is invoked',
      build: () {
        when(() => mockRepository.deleteCategory(any()))
            .thenAnswer((_) async {});
        return CategoriesCubit(categoriesRepository: mockRepository);
      },
      act: (cubit) => cubit.deleteCategory(sampleCategory),
      verify: (_) {
        verify(() => mockRepository.deleteCategory(sampleCategory.id)).called(1);
      },
    );
  });
}
