import 'package:sat_east_client/features/quiz/domain/entities/quiz.dart';

/// Route extra for the quiz result: the server report plus the title the
/// result heading names. That is the quiz session's title exactly as the
/// server sends it, numbered prefix included (e.g. "2.3 Systems of linear
/// equations"); the client has no unprefixed topic title on this route.
class QuizResultArgs {
  const QuizResultArgs({required this.report, this.topicTitle});

  final QuizReport report;
  final String? topicTitle;
}
