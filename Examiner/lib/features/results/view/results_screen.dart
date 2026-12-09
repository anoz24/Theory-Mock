import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/attempt_model.dart';
import '../../../data/models/question_model.dart';
import '../../../data/repositories/attempts_repository.dart';
import '../../../data/repositories/exams_repository.dart';
import '../cubit/results_cubit.dart';

class ResultsScreen extends StatelessWidget {
  final String examId;
  final String? examTitle;
  final String? initialAttemptId;

  const ResultsScreen({
    super.key,
    required this.examId,
    this.examTitle,
    this.initialAttemptId,
  });

  @override
  Widget build(BuildContext context) {
    ExamsRepository? examsRepository;
    try {
      examsRepository = context.read<ExamsRepository>();
    } catch (_) {
      examsRepository = null;
    }

    return BlocProvider(
      create: (context) => ResultsCubit(
        attemptsRepository: context.read<AttemptsRepository>(),
        examsRepository: examsRepository,
        initialAttemptId: initialAttemptId,
      )..loadResults(examId),
      child: ResultsView(
        examId: examId,
        examTitle: examTitle,
        initialAttemptId: initialAttemptId,
      ),
    );
  }
}

class ResultsView extends StatefulWidget {
  final String examId;
  final String? examTitle;
  final String? initialAttemptId;

  const ResultsView({
    super.key,
    required this.examId,
    this.examTitle,
    this.initialAttemptId,
  });

  @override
  State<ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends State<ResultsView> {
  final Map<String, GlobalKey> _attemptKeys = {};
  bool _didAutoScroll = false;

  String _formatDuration(int seconds) {
    final mins = seconds ~/ 60;
    final remainingSecs = seconds % 60;
    return '${mins}m ${remainingSecs}s';
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'finished':
        return AppTheme.signalEmerald;
      case 'timeout':
        return AppTheme.roadwayAmber;
      case 'quit':
        return AppTheme.regulatoryRed;
      default:
        return AppTheme.textMuted;
    }
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'finished':
        return 'Finished';
      case 'timeout':
        return 'Time expired';
      case 'quit':
        return 'Quit early';
      default:
        return status;
    }
  }

  void _maybeScrollToInitialAttempt(ResultsState state) {
    if (_didAutoScroll) return;
    final targetId = widget.initialAttemptId;
    if (targetId == null || state.status != ResultsStatus.success) return;

    final hasTarget = state.attempts.any((a) => a.id == targetId);
    if (!hasTarget) return;

    _didAutoScroll = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keyContext = _attemptKeys[targetId]?.currentContext;
      if (keyContext != null) {
        Scrollable.ensureVisible(
          keyContext,
          duration: const Duration(milliseconds: 300),
          alignment: 0.1,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat.yMMMd().add_jm();

    return BlocBuilder<ResultsCubit, ResultsState>(
      builder: (context, state) {
        final resolvedTitle = widget.examTitle ?? state.examTitle;
        final title = (resolvedTitle != null && resolvedTitle.isNotEmpty)
            ? 'Results: $resolvedTitle'
            : 'Exam Results';

        _maybeScrollToInitialAttempt(state);

        return Scaffold(
          appBar: AppBar(
            title: Text(title),
          ),
          body: _buildBody(context, state, dateFormat),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    ResultsState state,
    DateFormat dateFormat,
  ) {
    switch (state.status) {
      case ResultsStatus.initial:
      case ResultsStatus.loading:
        return const Center(child: CircularProgressIndicator());

      case ResultsStatus.failure:
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.regulatoryRed.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.error_outline,
                    size: 28,
                    color: AppTheme.regulatoryRed,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Failed to load results',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  state.errorMessage ?? 'An unknown error occurred',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textSecondary,
                      ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () =>
                      context.read<ResultsCubit>().loadResults(widget.examId),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        );

      case ResultsStatus.success:
        if (state.attempts.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: AppTheme.raisedColor,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.hairlineColor),
                    ),
                    child: const Icon(
                      Icons.fact_check_outlined,
                      size: 32,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No Completed Attempts',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Results will appear here as soon as candidates submit or finish their exams.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppTheme.textSecondary,
                        ),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: state.attempts.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final attempt = state.attempts[index];
            final isSelected = attempt.id == state.selectedAttemptId;
            final itemKey =
                _attemptKeys.putIfAbsent(attempt.id, () => GlobalKey());

            return _AttemptResultCard(
              key: itemKey,
              attempt: attempt,
              questions: state.questions,
              isSelected: isSelected,
              statusColor: _statusColor(attempt.status),
              statusLabel: _statusLabel(attempt.status),
              formattedDuration: _formatDuration(attempt.durationSec),
              submittedLabel: dateFormat.format(attempt.startedAt),
              onTap: () =>
                  context.read<ResultsCubit>().selectAttempt(attempt.id),
            );
          },
        );
    }
  }
}

class _AttemptResultCard extends StatelessWidget {
  final AttemptModel attempt;
  final List<QuestionModel> questions;
  final bool isSelected;
  final Color statusColor;
  final String statusLabel;
  final String formattedDuration;
  final String submittedLabel;
  final VoidCallback onTap;

  const _AttemptResultCard({
    super.key,
    required this.attempt,
    required this.questions,
    required this.isSelected,
    required this.statusColor,
    required this.statusLabel,
    required this.formattedDuration,
    required this.submittedLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scoreValue = questions.isNotEmpty
        ? '${attempt.score} / ${questions.length}'
        : '${attempt.score} pts';

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isSelected ? AppTheme.primaryColor : AppTheme.hairlineColor,
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      attempt.candidateName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _MetricTile(
                    icon: Icons.stars_outlined,
                    label: 'Score',
                    value: scoreValue,
                  ),
                  const SizedBox(width: 28),
                  _MetricTile(
                    icon: Icons.timer_outlined,
                    label: 'Time Taken',
                    value: formattedDuration,
                  ),
                ],
              ),
              const Divider(
                height: 24,
                color: AppTheme.hairlineColor,
              ),
              Row(
                children: [
                  const Icon(
                    Icons.access_time,
                    size: 14,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Submitted: $submittedLabel',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                        fontFeatures: [
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  if (questions.isNotEmpty)
                    Icon(
                      isSelected
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 18,
                      color: AppTheme.textMuted,
                    ),
                ],
              ),
              if (isSelected && questions.isNotEmpty) ...[
                const Divider(
                  height: 24,
                  color: AppTheme.hairlineColor,
                ),
                const Text(
                  'Answer Breakdown',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                ...List.generate(questions.length, (qIndex) {
                  final q = questions[qIndex];
                  final hasAnswer = attempt.answers.containsKey(q.id);
                  final candidateAnswer = attempt.answers[q.id];
                  final isCorrect =
                      hasAnswer && candidateAnswer == q.correctAnswer;

                  return Container(
                    margin: EdgeInsets.only(
                      bottom: qIndex < questions.length - 1 ? 8 : 0,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.raisedColor,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.hairlineColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Q${qIndex + 1}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textPrimary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (isCorrect
                                        ? AppTheme.signalEmerald
                                        : AppTheme.regulatoryRed)
                                    .withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                !hasAnswer
                                    ? 'Unanswered'
                                    : isCorrect
                                        ? 'Correct'
                                        : 'Incorrect',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isCorrect
                                      ? AppTheme.signalEmerald
                                      : AppTheme.regulatoryRed,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          q.text,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textPrimary,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Text(
                              'Candidate: ${!hasAnswer ? '—' : (candidateAnswer == true ? 'True' : 'False')}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: isCorrect
                                    ? AppTheme.signalEmerald
                                    : AppTheme.regulatoryRed,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Text(
                              'Key: ${q.correctAnswer ? 'True' : 'False'}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MetricTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppTheme.primaryColor),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
