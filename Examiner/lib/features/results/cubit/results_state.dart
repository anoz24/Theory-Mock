part of 'results_cubit.dart';

enum ResultsStatus { initial, loading, success, failure }

class ResultsState extends Equatable {
  final ResultsStatus status;
  final List<AttemptModel> attempts;
  final String? errorMessage;
  final String? examTitle;
  final List<QuestionModel> questions;
  final String? selectedAttemptId;

  const ResultsState({
    this.status = ResultsStatus.initial,
    this.attempts = const [],
    this.errorMessage,
    this.examTitle,
    this.questions = const [],
    this.selectedAttemptId,
  });

  ResultsState copyWith({
    ResultsStatus? status,
    List<AttemptModel>? attempts,
    String? errorMessage,
    String? examTitle,
    List<QuestionModel>? questions,
    String? selectedAttemptId,
    bool clearSelectedAttempt = false,
  }) {
    return ResultsState(
      status: status ?? this.status,
      attempts: attempts ?? this.attempts,
      errorMessage: errorMessage,
      examTitle: examTitle ?? this.examTitle,
      questions: questions ?? this.questions,
      selectedAttemptId: clearSelectedAttempt
          ? null
          : (selectedAttemptId ?? this.selectedAttemptId),
    );
  }

  @override
  List<Object?> get props => [
        status,
        attempts,
        errorMessage,
        examTitle,
        questions,
        selectedAttemptId,
      ];
}
