import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';

/// Route extra for the quiz result: the server report plus the title of the
/// quiz's topic, which the result heading names. The title is the quiz
/// session's own title (already on the client), so no server change.
class QuizResultArgs {
  const QuizResultArgs({required this.report, this.topicTitle});

  final QuizReport report;
  final String? topicTitle;
}
