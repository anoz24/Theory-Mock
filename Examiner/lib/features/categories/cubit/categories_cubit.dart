import 'dart:async';
import 'dart:io';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/category_model.dart';
import '../../../data/repositories/categories_repository.dart';

part 'categories_state.dart';

class CategoriesCubit extends Cubit<CategoriesState> {
  final CategoriesRepository categoriesRepository;
  StreamSubscription<List<CategoryModel>>? _subscription;

  CategoriesCubit({required this.categoriesRepository})
      : super(const CategoriesState());

  Future<void> loadCategories() async {
    await _subscription?.cancel();
    emit(state.copyWith(status: CategoriesStatus.loading));
    _subscription = categoriesRepository.getCategories().listen(
      (categories) {
        if (isClosed) return;
        emit(state.copyWith(
          status: CategoriesStatus.success,
          categories: categories,
        ));
      },
      onError: (error, _) {
        if (isClosed) return;
        emit(state.copyWith(
          status: CategoriesStatus.failure,
          errorMessage: error.toString(),
        ));
      },
    );
  }

  Future<void> addCategory({
    required String name,
    required File imageFile,
  }) async {
    emit(state.copyWith(
      actionStatus: CategoryActionStatus.loading,
      actionErrorMessage: null,
    ));
    try {
      await categoriesRepository.createCategory(
        name: name,
        imageFile: imageFile,
      );
      if (isClosed) return;
      emit(state.copyWith(actionStatus: CategoryActionStatus.success));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        actionStatus: CategoryActionStatus.failure,
        actionErrorMessage: e.toString(),
      ));
    }
  }

  Future<void> deleteCategory(CategoryModel category) async {
    try {
      await categoriesRepository.deleteCategory(category.id);
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        actionStatus: CategoryActionStatus.failure,
        actionErrorMessage: e.toString(),
      ));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
