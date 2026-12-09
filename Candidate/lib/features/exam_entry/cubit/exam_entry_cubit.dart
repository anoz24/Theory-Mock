import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/models/exam_model.dart';
import '../../../data/repositories/exams_repository.dart';

part 'exam_entry_state.dart';

class ExamEntryCubit extends Cubit<ExamEntryState> {
  final ExamsRepository examsRepository;
  StreamSubscription<ExamModel>? _examSubscription;

  ExamEntryCubit({required this.examsRepository})
      : super(const ExamEntryState());

  Future<void> watchExam({
    required String examId,
    required String uid,
  }) async {
    await _examSubscription?.cancel();
    emit(state.copyWith(status: ExamEntryStatus.loading));

    try {
      final alreadyTaken = await examsRepository.hasCandidateAttempted(
        examId,
        uid,
      );
      if (isClosed) return;
      emit(state.copyWith(hasAttempted: alreadyTaken));

      _examSubscription = examsRepository.getExam(examId).listen(
        (exam) {
          if (isClosed) return;
          emit(state.copyWith(
            status: ExamEntryStatus.success,
            exam: exam,
          ));
        },
        onError: (error, _) {
          if (isClosed) return;
          emit(state.copyWith(
            status: ExamEntryStatus.failure,
            errorMessage: error.toString(),
          ));
        },
      );
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamEntryStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> startExam({
    required String examId,
    required String uid,
    required String candidateName,
  }) async {
    emit(state.copyWith(
      admissionStatus: ExamAdmissionStatus.starting,
      errorMessage: null,
    ));

    try {
      final result = await examsRepository.startAttempt(
        examId: examId,
        uid: uid,
        candidateName: candidateName,
      );
      if (isClosed) return;

      switch (result) {
        case Admitted(:final attempt):
          emit(state.copyWith(
            admissionStatus: ExamAdmissionStatus.admitted,
            admittedAttempt: attempt,
            hasAttempted: true,
          ));
        case Full():
          emit(state.copyWith(
            admissionStatus: ExamAdmissionStatus.full,
          ));
        case AlreadyTaken():
          emit(state.copyWith(
            admissionStatus: ExamAdmissionStatus.alreadyTaken,
            hasAttempted: true,
          ));
      }
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        admissionStatus: ExamAdmissionStatus.error,
        errorMessage: e.toString(),
      ));
    }
  }

  @override
  Future<void> close() async {
    await _examSubscription?.cancel();
    return super.close();
  }
}
