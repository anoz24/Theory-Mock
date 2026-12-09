const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
const { logger } = require("firebase-functions");
const admin = require("firebase-admin");

if (!admin.apps.length) {
  admin.initializeApp();
}

const EXAMINERS_TOPIC = "examiners";

function formatDuration(durationSec) {
  const total = Math.max(0, Math.floor(Number(durationSec) || 0));
  const mins = Math.floor(total / 60);
  const secs = total % 60;
  return `${mins}m ${secs}s`;
}

exports.formatDuration = formatDuration;

exports.onAttemptCompleted = onDocumentUpdated(
  "attempts/{attemptId}",
  async (event) => {
    const before = event.data?.before?.data();
    const after = event.data?.after?.data();

    if (!before || !after) return;

    const wasActive = before.status === "active";
    const isCompleted =
      after.status === "finished" || after.status === "timeout";

    if (!wasActive || !isCompleted) return;

    const attemptId = event.params.attemptId;
    const examId = String(after.examId || "");
    const candidateId = String(after.candidateId || "");
    const candidateName = String(after.candidateName || "Candidate");
    const score = Number(after.score) || 0;
    const durationSec = Number(after.durationSec) || 0;
    const status = String(after.status);

    let examTitle = "";
    let totalQuestions = 0;

    if (examId) {
      const db = admin.firestore();
      const [examDoc, questionsSnap] = await Promise.all([
        db.collection("exams").doc(examId).get(),
        db.collection("exams").doc(examId).collection("questions").get(),
      ]);

      if (examDoc.exists) {
        examTitle = String(examDoc.data()?.title || "");
      }
      totalQuestions = questionsSnap.size;
    }

    const formattedDuration = formatDuration(durationSec);
    const title = examTitle
      ? `${candidateName} finished ${examTitle}`
      : `${candidateName} finished an exam`;
    const scoreText =
      totalQuestions > 0 ? `${score}/${totalQuestions}` : `${score}`;
    const body = `Score: ${scoreText} • Time taken: ${formattedDuration}`;

    const message = {
      topic: EXAMINERS_TOPIC,
      notification: {
        title,
        body,
      },
      data: {
        type: "exam_finished",
        attemptId: String(attemptId),
        examId,
        candidateId,
        candidateName,
        examTitle,
        score: String(score),
        totalQuestions: String(totalQuestions),
        durationSec: String(durationSec),
        status,
      },
      android: {
        priority: "high",
        notification: {
          channelId: "exam_completions",
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
          },
        },
      },
    };

    const response = await admin.messaging().send(message);
    logger.info("Sent exam completion FCM notification", {
      attemptId,
      examId,
      status,
      messageId: response,
    });
  }
);
