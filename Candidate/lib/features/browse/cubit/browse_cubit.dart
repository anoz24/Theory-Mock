import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/exam_model.dart';
import '../../../data/repositories/categories_repository.dart';
import '../../../data/repositories/exams_repository.dart';

part 'browse_state.dart';

class BrowseCubit extends Cubit<BrowseState> {
  final CategoriesRepository categoriesRepository;
  final ExamsRepository examsRepository;
  StreamSubscription<List<CategoryModel>>? _categoriesSubscription;
  StreamSubscription<List<ExamModel>>? _examsSubscription;

  BrowseCubit({
    required this.categoriesRepository,
    required this.examsRepository,
  }) : super(const BrowseState());

  Future<void> loadCategories() async {
    await _categoriesSubscription?.cancel();
    emit(state.copyWith(categoriesStatus: BrowseStatus.loading));
    _categoriesSubscription = categoriesRepository.getCategories().listen(
      (categories) {
        if (isClosed) return;
        emit(state.copyWith(
          categoriesStatus: BrowseStatus.success,
          categories: categories,
        ));
      },
      onError: (error, _) {
        if (isClosed) return;
        emit(state.copyWith(
          categoriesStatus: BrowseStatus.failure,
          errorMessage: error.toString(),
        ));
      },
    );
  }

  Future<void> loadExamsByCategory(String categoryId) async {
    await _examsSubscription?.cancel();
    emit(state.copyWith(
      examsStatus: BrowseStatus.loading,
      selectedCategoryId: categoryId,
    ));

    _examsSubscription = examsRepository
        .getExamsForCategory(
          categoryId,
          dateFilter: state.selectedDate,
        )
        .listen(
      (exams) {
        if (isClosed) return;
        emit(state.copyWith(
          examsStatus: BrowseStatus.success,
          exams: exams,
        ));
      },
      onError: (error, _) {
        if (isClosed) return;
        emit(state.copyWith(
          examsStatus: BrowseStatus.failure,
          errorMessage: error.toString(),
        ));
      },
    );
  }

  Future<void> filterByDate(DateTime? date) async {
    emit(state.copyWith(
      selectedDate: date,
      clearDateFilter: date == null,
    ));

    if (state.selectedCategoryId != null) {
      await _examsSubscription?.cancel();
      emit(state.copyWith(examsStatus: BrowseStatus.loading));
      _examsSubscription = examsRepository
          .getExamsForCategory(
            state.selectedCategoryId!,
            dateFilter: date,
          )
          .listen(
        (exams) {
          if (isClosed) return;
          emit(state.copyWith(
            examsStatus: BrowseStatus.success,
            exams: exams,
          ));
        },
        onError: (error, _) {
          if (isClosed) return;
          emit(state.copyWith(
            examsStatus: BrowseStatus.failure,
            errorMessage: error.toString(),
          ));
        },
      );
    }
  }

  Future<void> clearDateFilter() => filterByDate(null);

  @override
  Future<void> close() async {
    await _categoriesSubscription?.cancel();
    await _examsSubscription?.cancel();
    return super.close();
  }
}
