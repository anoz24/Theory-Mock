import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:googleapis_auth/auth_io.dart';

class NotificationsRepository {
  static const String examinersTopic = 'examiners';
  static const List<String> _scopes = [
    'https://www.googleapis.com/auth/firebase.messaging',
  ];

  static String formatDuration(int durationSec) {
    final total = durationSec < 0 ? 0 : durationSec;
    final mins = total ~/ 60;
    final secs = total % 60;
    return '${mins}m ${secs}s';
  }

  static Map<String, dynamic> buildFcmPayload({
    required String attemptId,
    required String examId,
    required String examTitle,
    required String candidateId,
    required String candidateName,
    required int score,
    required int totalQuestions,
    required int durationSec,
    required String status,
  }) {
    final formattedDuration = formatDuration(durationSec);
    final title = examTitle.isNotEmpty
        ? '$candidateName finished $examTitle'
        : '$candidateName finished an exam';
    final scoreText =
        totalQuestions > 0 ? '$score/$totalQuestions' : '$score';
    final body = 'Score: $scoreText • Time taken: $formattedDuration';

    return {
      'message': {
        'topic': examinersTopic,
        'notification': {
          'title': title,
          'body': body,
        },
        'data': {
          'type': 'exam_finished',
          'attemptId': attemptId,
          'examId': examId,
          'candidateId': candidateId,
          'candidateName': candidateName,
          'examTitle': examTitle,
          'score': score.toString(),
          'totalQuestions': totalQuestions.toString(),
          'durationSec': durationSec.toString(),
          'status': status,
        },
        'android': {
          'priority': 'HIGH',
          'notification': {
            'channel_id': 'exam_completions',
          },
        },
      },
    };
  }

  Future<String?> _loadServiceAccountJson() async {
    try {
      return await rootBundle.loadString('assets/firebase/service-account.json');
    } catch (_) {
      // Fallback: pick any *.json file inside assets/firebase/
    }

    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final jsonAssets = manifest
          .listAssets()
          .where((key) =>
              key.startsWith('assets/firebase/') && key.endsWith('.json'))
          .toList();
      if (jsonAssets.isEmpty) {
        debugPrint(
          'No Firebase service account JSON found in assets/firebase/. '
          'Skipping FCM push.',
        );
        return null;
      }
      return await rootBundle.loadString(jsonAssets.first);
    } catch (e) {
      debugPrint('Failed to load service account JSON: $e');
      return null;
    }
  }

  Future<void> sendExamCompletedNotification({
    required String attemptId,
    required String examId,
    required String examTitle,
    required String candidateId,
    required String candidateName,
    required int score,
    required int totalQuestions,
    required int durationSec,
    required String status,
  }) async {
    final jsonString = await _loadServiceAccountJson();
    if (jsonString == null) return;

    AutoRefreshingAuthClient? client;
    try {
      final jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
      final projectId = jsonMap['project_id'] as String?;
      if (projectId == null || projectId.isEmpty) {
        debugPrint('Service account JSON missing project_id.');
        return;
      }

      final credentials = ServiceAccountCredentials.fromJson(jsonMap);
      client = await clientViaServiceAccount(credentials, _scopes);

      final uri = Uri.parse(
        'https://fcm.googleapis.com/v1/projects/$projectId/messages:send',
      );
      final payload = buildFcmPayload(
        attemptId: attemptId,
        examId: examId,
        examTitle: examTitle,
        candidateId: candidateId,
        candidateName: candidateName,
        score: score,
        totalQuestions: totalQuestions,
        durationSec: durationSec,
        status: status,
      );

      final response = await client.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      if (response.statusCode < 200 || response.statusCode >= 300) {
        debugPrint(
          'FCM send failed (${response.statusCode}): ${response.body}',
        );
      }
    } catch (e) {
      debugPrint('Error sending FCM notification: $e');
    } finally {
      client?.close();
    }
  }
}
