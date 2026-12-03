import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';

MapTopic _topic(String id, TopicStatus status) => MapTopic(
  id: id,
  slug: id,
  title: id,
  sortLabel: id,
  isFreePreview: false,
  status: status,
  lockReason: null,
);

void main() {
  const algebra = <TopicStatus>[
    TopicStatus.completed,
    TopicStatus.completed,
    TopicStatus.open,
  ];
  final map = CourseMap(
    courseId: 'c1',
    slug: 'sat-math',
    title: 'SAT Math',
    continueTopic: null,
    units: [
      MapUnit(
        title: 'Algebra',
        topics: [
          for (final (i, status) in algebra.indexed) _topic('a$i', status),
        ],
      ),
      MapUnit(
        title: 'Geometry',
        topics: [
          _topic('g1', TopicStatus.completed),
          _topic('g2', TopicStatus.locked),
        ],
      ),
      const MapUnit(title: 'Empty', topics: []),
    ],
  );

  test('LRN-01: a unit counts its passed topics', () {
    expect(map.units.map((unit) => unit.passedCount), [2, 1, 0]);
  });

  test('LRN-01: a map counts passed and all topics across units', () {
    expect(map.passedCount, 3);
    expect(map.topicCount, 5);
  });
}
