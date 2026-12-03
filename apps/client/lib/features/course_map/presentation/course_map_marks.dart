import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';

/// How a topic shows on the course map path.
enum TopicMark { passed, current, open, locked }

/// The continue topic is current and opens inline; any other open topic is
/// plain open.
TopicMark topicMarkOf(MapTopic topic, ContinueTopic? continueTopic) =>
    switch (topic.status) {
      TopicStatus.completed => TopicMark.passed,
      TopicStatus.locked => TopicMark.locked,
      TopicStatus.open when topic.id == continueTopic?.topicId =>
        TopicMark.current,
      TopicStatus.open => TopicMark.open,
    };

/// How far the unit's rail fills: its passed share of the topics.
double railFraction(MapUnit unit) =>
    unit.topics.isEmpty ? 0 : unit.passedCount / unit.topics.length;
