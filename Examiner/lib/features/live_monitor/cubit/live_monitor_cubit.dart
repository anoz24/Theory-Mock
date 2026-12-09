import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/models/question_model.dart';
import '../../../data/repositories/attempts_repository.dart';
import '../../../data/repositories/exams_repository.dart';

part 'live_monitor_state.dart';

class LiveMonitorCubit extends Cubit<LiveMonitorState> {
  final AttemptsRepository attemptsRepository;
  final ExamsRepository examsRepository;
  StreamSubscription<List<AttemptModel>>? _subscription;

  LiveMonitorCubit({
    required this.attemptsRepository,
    required this.examsRepository,
  }) : super(const LiveMonitorState());

  Future<void> watchActiveAttempts(String examId) async {
    await _subscription?.cancel();
    emit(state.copyWith(
      status: LiveMonitorStatus.loading,
      examId: examId,
    ));

    try {
      final questions = await examsRepository.getQuestionsForExam(examId);
      if (isClosed) return;
      emit(state.copyWith(questions: questions));

      _subscription = attemptsRepository.getActiveAttempts(examId).listen(
        (attempts) {
          if (isClosed) return;
          String? nextSelectedId = state.selectedCandidateId;
          final candidateExists = attempts.any(
            (a) => a.candidateId == nextSelectedId,
          );
          if (!candidateExists) {
            nextSelectedId =
                attempts.isNotEmpty ? attempts.first.candidateId : null;
          }

          emit(state.copyWith(
            status: LiveMonitorStatus.success,
            activeAttempts: attempts,
            selectedCandidateId: nextSelectedId,
          ));
        },
        onError: (error, _) {
          if (isClosed) return;
          emit(state.copyWith(
            status: LiveMonitorStatus.failure,
            errorMessage: error.toString(),
          ));
        },
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: LiveMonitorStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  void selectCandidate(String candidateId) {
    emit(state.copyWith(selectedCandidateId: candidateId));
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
