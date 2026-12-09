import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/models/question_model.dart';
import '../../../data/repositories/attempts_repository.dart';
import '../../../data/repositories/exams_repository.dart';

part 'results_state.dart';

class ResultsCubit extends Cubit<ResultsState> {
  final AttemptsRepository attemptsRepository;
  final ExamsRepository? examsRepository;
  StreamSubscription<List<AttemptModel>>? _subscription;

  ResultsCubit({
    required this.attemptsRepository,
    this.examsRepository,
    String? initialAttemptId,
  }) : super(ResultsState(selectedAttemptId: initialAttemptId));

  Future<void> loadResults(String examId) async {
    await _subscription?.cancel();
    emit(state.copyWith(status: ResultsStatus.loading));

    if (examsRepository != null) {
      try {
        final exam = await examsRepository!.getExamById(examId);
        final questions = await examsRepository!.getQuestionsForExam(examId);
        if (isClosed) return;
        emit(state.copyWith(
          examTitle: exam?.title,
          questions: questions,
        ));
      } catch (_) {
        // Non-fatal: results list can still load even if question breakdown fails
      }
    }

    _subscription = attemptsRepository.getFinishedAttempts(examId).listen(
      (attempts) {
        if (isClosed) return;
        emit(state.copyWith(
          status: ResultsStatus.success,
          attempts: attempts,
        ));
      },
      onError: (error, _) {
        if (isClosed) return;
        emit(state.copyWith(
          status: ResultsStatus.failure,
          errorMessage: error.toString(),
        ));
      },
    );
  }

  void selectAttempt(String? attemptId) {
    if (attemptId == null || state.selectedAttemptId == attemptId) {
      emit(state.copyWith(clearSelectedAttempt: true));
    } else {
      emit(state.copyWith(selectedAttemptId: attemptId));
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
