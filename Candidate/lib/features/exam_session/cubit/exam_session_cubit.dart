import 'dart:async';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/models/question_model.dart';
import '../../../data/repositories/exams_repository.dart';
import '../../../data/repositories/notifications_repository.dart';

part 'exam_session_state.dart';

class ExamSessionCubit extends Cubit<ExamSessionState> {
  final ExamsRepository examsRepository;
  final NotificationsRepository? notificationsRepository;
  StreamSubscription<int>? _timerSubscription;

  ExamSessionCubit({
    required this.examsRepository,
    this.notificationsRepository,
  }) : super(const ExamSessionState());

  Future<void> initSession({
    required String examId,
    required String uid,
    AttemptModel? initialAttempt,
  }) async {
    emit(state.copyWith(
      status: ExamSessionStatus.loading,
      examId: examId,
      uid: uid,
    ));

    try {
      final questions = await examsRepository.getQuestionsForExam(examId);

      AttemptModel? attempt = initialAttempt;
      attempt ??= await examsRepository.getAttempt(examId, uid).first;
      if (isClosed) return;

      if (attempt == null) {
        emit(state.copyWith(
          status: ExamSessionStatus.failure,
          errorMessage: 'Attempt record not found',
        ));
        return;
      }

      if (attempt.status != 'active') {
        emit(state.copyWith(
          status: _mapStatus(attempt.status),
          attempt: attempt,
          questions: questions,
          score: attempt.score,
        ));
        return;
      }

      final totalSeconds =
          attempt.endsAt.difference(attempt.startedAt).inSeconds;
      final remaining = attempt.endsAt.difference(DateTime.now()).inSeconds;

      if (remaining <= 0) {
        await handleTimeExpired();
        return;
      }

      emit(state.copyWith(
        status: ExamSessionStatus.active,
        questions: questions,
        attempt: attempt,
        currentIndex: attempt.currentIndex.clamp(
          0,
          questions.isNotEmpty ? questions.length - 1 : 0,
        ),
        answers: Map<String, bool>.from(attempt.answers),
        remainingSeconds: remaining,
        totalDurationSeconds: totalSeconds > 0 ? totalSeconds : remaining,
      ));

      await _timerSubscription?.cancel();
      _timerSubscription = Stream.periodic(
        const Duration(seconds: 1),
        (x) => remaining - x - 1,
      ).listen((rem) {
        if (isClosed) return;
        if (rem > 0) {
          _onTimerTicked(rem);
        } else {
          handleTimeExpired();
        }
      });
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamSessionStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  void _onTimerTicked(int remainingSeconds) {
    if (!isClosed && state.status == ExamSessionStatus.active) {
      emit(state.copyWith(remainingSeconds: remainingSeconds));
    }
  }

  Future<void> selectAnswer({
    required String questionId,
    required bool answer,
  }) async {
    final updatedAnswers = Map<String, bool>.from(state.answers)
      ..[questionId] = answer;

    emit(state.copyWith(answers: updatedAnswers));

    try {
      await examsRepository.updateAttemptProgress(
        examId: state.examId,
        uid: state.uid,
        answers: updatedAnswers,
        currentIndex: state.currentIndex,
      );
    } catch (_) {
      // Background write failure shouldn't freeze the candidate's screen
    }
  }

  Future<void> goToQuestion(int index) async {
    if (index < 0 || index >= state.questions.length) return;
    emit(state.copyWith(currentIndex: index));

    try {
      await examsRepository.updateAttemptProgress(
        examId: state.examId,
        uid: state.uid,
        answers: state.answers,
        currentIndex: index,
      );
    } catch (_) {}
  }

  Future<void> nextQuestion() => goToQuestion(state.currentIndex + 1);

  Future<void> previousQuestion() => goToQuestion(state.currentIndex - 1);

  Future<void> finishExam() async {
    await _timerSubscription?.cancel();
    emit(state.copyWith(status: ExamSessionStatus.submitting));

    final score = _computeScore();
    final durationSec = (state.totalDurationSeconds - state.remainingSeconds)
        .clamp(0, state.totalDurationSeconds);

    try {
      await examsRepository.finishAttempt(
        examId: state.examId,
        uid: state.uid,
        score: score,
        durationSec: durationSec,
      );
      if (isClosed) return;

      await _notifyExaminer(
        score: score,
        durationSec: durationSec,
        status: 'finished',
      );
      if (isClosed) return;

      emit(state.copyWith(
        status: ExamSessionStatus.finished,
        score: score,
        attempt: state.attempt?.copyWith(
          status: 'finished',
          score: score,
          durationSec: durationSec,
        ),
      ));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamSessionStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> quitExam() async {
    await _timerSubscription?.cancel();
    emit(state.copyWith(status: ExamSessionStatus.submitting));

    final durationSec = (state.totalDurationSeconds - state.remainingSeconds)
        .clamp(0, state.totalDurationSeconds);

    try {
      await examsRepository.quitAttempt(
        examId: state.examId,
        uid: state.uid,
        durationSec: durationSec,
      );
      if (isClosed) return;

      emit(state.copyWith(
        status: ExamSessionStatus.quit,
        score: 0,
        attempt: state.attempt?.copyWith(
          status: 'quit',
          score: 0,
          durationSec: durationSec,
        ),
      ));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamSessionStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> handleTimeExpired() async {
    await _timerSubscription?.cancel();
    emit(state.copyWith(
      status: ExamSessionStatus.submitting,
      remainingSeconds: 0,
    ));

    final score = _computeScore();
    final durationSec = state.totalDurationSeconds;

    try {
      await examsRepository.timeoutAttempt(
        examId: state.examId,
        uid: state.uid,
        score: score,
        durationSec: durationSec,
      );
      if (isClosed) return;

      await _notifyExaminer(
        score: score,
        durationSec: durationSec,
        status: 'timeout',
      );
      if (isClosed) return;

      emit(state.copyWith(
        status: ExamSessionStatus.timeout,
        score: score,
        attempt: state.attempt?.copyWith(
          status: 'timeout',
          score: score,
          durationSec: durationSec,
        ),
      ));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamSessionStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }

  Future<void> _notifyExaminer({
    required int score,
    required int durationSec,
    required String status,
  }) async {
    if (notificationsRepository == null) return;
    try {
      var examTitle = '';
      try {
        final exam = await examsRepository.getExam(state.examId).first;
        examTitle = exam.title;
      } catch (_) {}

      await notificationsRepository!.sendExamCompletedNotification(
        attemptId: state.attempt?.id ?? '${state.examId}_${state.uid}',
        examId: state.examId,
        examTitle: examTitle,
        candidateId: state.uid,
        candidateName: state.attempt?.candidateName ?? 'Candidate',
        score: score,
        totalQuestions: state.questions.length,
        durationSec: durationSec,
        status: status,
      );
    } catch (_) {
      // Non-fatal: attempt submission already succeeded
    }
  }

  int _computeScore() {
    var score = 0;
    for (final q in state.questions) {
      if (state.answers.containsKey(q.id) &&
          state.answers[q.id] == q.correctAnswer) {
        score++;
      }
    }
    return score;
  }

  ExamSessionStatus _mapStatus(String status) {
    switch (status) {
      case 'finished':
        return ExamSessionStatus.finished;
      case 'timeout':
        return ExamSessionStatus.timeout;
      case 'quit':
        return ExamSessionStatus.quit;
      default:
        return ExamSessionStatus.active;
    }
  }

  @override
  Future<void> close() async {
    await _timerSubscription?.cancel();
    return super.close();
  }
}
