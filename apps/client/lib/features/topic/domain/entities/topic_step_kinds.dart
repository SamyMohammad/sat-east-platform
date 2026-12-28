import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';

/// The five steps a topic can have, in order.
enum TopicStepKind { video, notes, practice, homework, quiz }

/// The steps [topic] has, in order: a topic without videos or notes skips
/// those, a skipped homework is left out, and a staff preview has only the
/// video and notes.
List<TopicStepKind> topicStepKindsOf(TopicDetail topic) => [
  if (topic.videos.isNotEmpty) TopicStepKind.video,
  if (topic.notes.isNotEmpty) TopicStepKind.notes,
  if (!topic.staffPreview) ...[
    TopicStepKind.practice,
    if (topic.homework.state != HomeworkState.skipped) TopicStepKind.homework,
    TopicStepKind.quiz,
  ],
];
