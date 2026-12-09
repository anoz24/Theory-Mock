import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../data/models/exam_model.dart';
import '../../../data/models/question_model.dart';
import '../../../data/repositories/exams_repository.dart';

part 'exam_form_state.dart';

class ExamFormCubit extends Cubit<ExamFormState> {
  final ExamsRepository examsRepository;

  ExamFormCubit({
    required this.examsRepository,
    required String categoryId,
    DateTime? initialDate,
  }) : super(ExamFormState(
          categoryId: categoryId,
          date: initialDate ?? DateTime.now(),
        ));

  void updateTitle(String title) {
    emit(state.copyWith(
      title: title,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void updateDate(DateTime date) {
    emit(state.copyWith(
      date: date,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void updateDuration(int durationMin) {
    emit(state.copyWith(
      durationMin: durationMin,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void toggleShowScore(bool showScore) {
    emit(state.copyWith(
      showScore: showScore,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void addQuestion() {
    final updated = List<QuestionDraft>.from(state.questions)
      ..add(QuestionDraft(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        text: '',
        correctAnswer: true,
      ));
    emit(state.copyWith(
      questions: updated,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void removeQuestion(int index) {
    if (index < 0 || index >= state.questions.length) return;
    final updated = List<QuestionDraft>.from(state.questions)..removeAt(index);
    emit(state.copyWith(
      questions: updated,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void updateQuestionText({required int index, required String text}) {
    if (index < 0 || index >= state.questions.length) return;
    final updated = List<QuestionDraft>.from(state.questions);
    updated[index] = updated[index].copyWith(text: text);
    emit(state.copyWith(
      questions: updated,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  void updateQuestionAnswer({
    required int index,
    required bool correctAnswer,
  }) {
    if (index < 0 || index >= state.questions.length) return;
    final updated = List<QuestionDraft>.from(state.questions);
    updated[index] = updated[index].copyWith(correctAnswer: correctAnswer);
    emit(state.copyWith(
      questions: updated,
      status: ExamFormStatus.initial,
      errorMessage: null,
    ));
  }

  Future<void> submitForm() async {
    final trimmedTitle = state.title.trim();
    if (trimmedTitle.isEmpty) {
      emit(state.copyWith(
        status: ExamFormStatus.failure,
        errorMessage: 'Exam title is required',
      ));
      return;
    }

    if (state.durationMin <= 0) {
      emit(state.copyWith(
        status: ExamFormStatus.failure,
        errorMessage: 'Duration must be greater than 0 minutes',
      ));
      return;
    }

    if (state.questions.isEmpty) {
      emit(state.copyWith(
        status: ExamFormStatus.failure,
        errorMessage: 'At least one question is required',
      ));
      return;
    }

    for (var i = 0; i < state.questions.length; i++) {
      if (state.questions[i].text.trim().isEmpty) {
        emit(state.copyWith(
          status: ExamFormStatus.failure,
          errorMessage: 'Question ${i + 1} cannot be empty',
        ));
        return;
      }
    }

    emit(state.copyWith(status: ExamFormStatus.submitting));

    try {
      final exam = ExamModel(
        id: '',
        categoryId: state.categoryId,
        title: trimmedTitle,
        date: state.date,
        durationMin: state.durationMin,
        showScore: state.showScore,
      );

      final questions = state.questions.asMap().entries.map((entry) {
        return QuestionModel(
          id: '',
          text: entry.value.text.trim(),
          correctAnswer: entry.value.correctAnswer,
          order: entry.key,
        );
      }).toList();

      await examsRepository.createExam(
        exam: exam,
        questions: questions,
      );
      if (isClosed) return;

      emit(state.copyWith(status: ExamFormStatus.success));
    } catch (e) {
      if (isClosed) return;
      emit(state.copyWith(
        status: ExamFormStatus.failure,
        errorMessage: e.toString(),
      ));
    }
  }
}
