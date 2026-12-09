import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/repositories/exams_repository.dart';
import 'result_state.dart';

class ResultCubit extends Cubit<ResultState> {
  final ExamsRepository examsRepository;

  ResultCubit({required this.examsRepository}) : super(const ResultState());

  Future<void> loadResult({
    required String examId,
    required String uid,
    AttemptModel? initialAttempt,
  }) async {
    emit(state.copyWith(status: ResultStatus.loading));

    try {
      final exam = await examsRepository.getExam(examId).first;
      AttemptModel? fetchedAttempt;
      try {
        fetchedAttempt = await examsRepository.getAttempt(examId, uid).first;
      } catch (_) {
        if (initialAttempt == null) rethrow;
      }
      final attempt =
          (fetchedAttempt != null && fetchedAttempt.status != 'active')
              ? fetchedAttempt
              : (initialAttempt ?? fetchedAttempt);
      final questions = await examsRepository.getQuestionsForExam(examId);

      emit(state.copyWith(
        status: ResultStatus.success,
        examTitle: exam.title,
        showScore: exam.showScore,
        candidateName: attempt?.candidateName ?? 'Candidate',
        attemptStatus: attempt?.status ?? 'finished',
        score: attempt?.score ?? 0,
        totalQuestions: questions.length,
        durationSec: attempt?.durationSec ?? 0,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: ResultStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }
}

