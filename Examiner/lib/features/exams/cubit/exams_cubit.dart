import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/exam_model.dart';
import '../../../data/repositories/exams_repository.dart';

part 'exams_state.dart';

class ExamsCubit extends Cubit<ExamsState> {
  final ExamsRepository examsRepository;
  StreamSubscription<List<ExamModel>>? _subscription;

  ExamsCubit({required this.examsRepository}) : super(const ExamsState());

  Future<void> loadExams(String categoryId) async {
    await _subscription?.cancel();
    emit(state.copyWith(status: ExamsStatus.loading));
    _subscription = examsRepository.getExamsForCategory(categoryId).listen(
      (exams) {
        if (isClosed) return;
        emit(state.copyWith(
          status: ExamsStatus.success,
          exams: exams,
        ));
      },
      onError: (error, _) {
        if (isClosed) return;
        emit(state.copyWith(
          status: ExamsStatus.failure,
          errorMessage: error.toString(),
        ));
      },
    );
  }

  Future<void> deleteExam(String examId) async {
    try {
      await examsRepository.deleteExam(examId);
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(actionErrorMessage: e.toString()));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
