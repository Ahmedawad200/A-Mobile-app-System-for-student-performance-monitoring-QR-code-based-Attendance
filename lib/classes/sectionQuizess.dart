import 'package:flutter/foundation.dart';

class SectionQuizzes {
  String quizId;
  double score;

  SectionQuizzes({
    required this.quizId,
    required this.score,
  });

   void submitQuiz() {
    if (kDebugMode) debugPrint('Submitting quiz $quizId with score: $score');
  }

   Map<String, dynamic> getQuizDetails() {
    if (kDebugMode) debugPrint('Getting details for quiz: $quizId');
    return {'quizId': quizId, 'score': score};
  }
}