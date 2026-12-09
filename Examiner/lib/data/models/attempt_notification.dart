import 'dart:convert';
import 'package:equatable/equatable.dart';

class NotificationNavigationTarget extends Equatable {
  final String examId;
  final String attemptId;
  final String candidateId;
  final String? examTitle;

  const NotificationNavigationTarget({
    required this.examId,
    required this.attemptId,
    this.candidateId = '',
    this.examTitle,
  });

  String toJson() {
    return jsonEncode({
      'examId': examId,
      'attemptId': attemptId,
      'candidateId': candidateId,
      if (examTitle != null && examTitle!.isNotEmpty) 'examTitle': examTitle,
    });
  }

  static NotificationNavigationTarget? fromJson(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return fromDataMap(decoded);
      }
      if (decoded is Map) {
        return fromDataMap(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  static NotificationNavigationTarget? fromDataMap(Map<String, dynamic> data) {
    final examId = data['examId']?.toString().trim() ?? '';
    final candidateId = data['candidateId']?.toString().trim() ?? '';
    var attemptId = data['attemptId']?.toString().trim() ?? '';
    if (attemptId.isEmpty && examId.isNotEmpty && candidateId.isNotEmpty) {
      attemptId = '${examId}_$candidateId';
    }
    if (examId.isEmpty || attemptId.isEmpty) return null;

    final examTitle = data['examTitle']?.toString().trim();
    return NotificationNavigationTarget(
      examId: examId,
      attemptId: attemptId,
      candidateId: candidateId,
      examTitle: (examTitle == null || examTitle.isEmpty) ? null : examTitle,
    );
  }

  @override
  List<Object?> get props => [examId, attemptId, candidateId, examTitle];
}

class AttemptNotification extends Equatable {
  final String attemptId;
  final String examId;
  final String examTitle;
  final String candidateId;
  final String candidateName;
  final int score;
  final int totalQuestions;
  final int durationSec;
  final String status;
  final DateTime timestamp;

  const AttemptNotification({
    required this.attemptId,
    required this.examId,
    this.examTitle = '',
    this.candidateId = '',
    required this.candidateName,
    required this.score,
    this.totalQuestions = 0,
    required this.durationSec,
    required this.status,
    required this.timestamp,
  });

  String get formattedDuration {
    final mins = durationSec ~/ 60;
    final secs = durationSec % 60;
    return '${mins}m ${secs}s';
  }

  String get scoreLabel =>
      totalQuestions > 0 ? '$score/$totalQuestions' : '$score';

  String get title => examTitle.isNotEmpty
      ? '$candidateName finished $examTitle'
      : '$candidateName finished an exam';

  String get body => 'Score: $scoreLabel • Time taken: $formattedDuration';

  NotificationNavigationTarget get navigationTarget =>
      NotificationNavigationTarget(
        examId: examId,
        attemptId: attemptId,
        candidateId: candidateId,
        examTitle: examTitle.isNotEmpty ? examTitle : null,
      );

  AttemptNotification copyWith({
    String? attemptId,
    String? examId,
    String? examTitle,
    String? candidateId,
    String? candidateName,
    int? score,
    int? totalQuestions,
    int? durationSec,
    String? status,
    DateTime? timestamp,
  }) {
    return AttemptNotification(
      attemptId: attemptId ?? this.attemptId,
      examId: examId ?? this.examId,
      examTitle: examTitle ?? this.examTitle,
      candidateId: candidateId ?? this.candidateId,
      candidateName: candidateName ?? this.candidateName,
      score: score ?? this.score,
      totalQuestions: totalQuestions ?? this.totalQuestions,
      durationSec: durationSec ?? this.durationSec,
      status: status ?? this.status,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  List<Object?> get props => [
        attemptId,
        examId,
        examTitle,
        candidateId,
        candidateName,
        score,
        totalQuestions,
        durationSec,
        status,
        timestamp,
      ];
}
