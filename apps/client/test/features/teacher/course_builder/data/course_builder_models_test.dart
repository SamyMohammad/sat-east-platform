import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/course_builder/data/models/course_builder_models.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';

import '../builder_fixtures.dart';

void main() {
  test('C-1: parses full tree including drafts, flags and references', () {
    final tree = courseTreeFromJson(treeJson);
    expect(tree.courseId, 'c1');
    expect(tree.code, 'SAT');
    expect(tree.units.first.topics.first.isPublished, isFalse);
    expect(tree.units.first.inUse, isTrue);
    final topic = tree.units.first.topics.last;
    expect(topic.isFreePreview, isTrue);
    expect(topic.subtopicCount, 0);
    expect(topic.subtopics, isEmpty);
    expect(tree.units.first.topics.first.subtopics.last.title, 'Algebra');
  });
  test('CRS-02: parses readiness counts and thresholds', () {
    final tree = courseTreeFromJson(treeJson);
    expect(
      tree.units.first.topics.first.readiness,
      const TopicReadiness(
        videos: 1,
        notes: 0,
        practice: 4,
        quiz: 0,
        practiceMin: 10,
        homeworkSize: 20,
        quizSize: 12,
      ),
    );
    expect(tree.units.first.topics.last.readiness?.isComplete, isTrue);
  });
  test('CRS-02: absent readiness key parses to null', () {
    final topic = Map<String, Object?>.of(
      (((treeJson['units']! as List).first as Map)['topics']! as List).first
          as Map<String, Object?>,
    )..remove('readiness');
    final tree = courseTreeFromJson({
      ...treeJson,
      'units': [
        {
          'id': 'u1',
          'title': 'Algebra',
          'sort': 1,
          'in_use': true,
          'topics': [topic],
        },
      ],
    });
    expect(tree.units.first.topics.first.readiness, isNull);
  });
  for (final bad in <String, Object?>{
    'not an object': 'oops',
    'missing key': {'videos': 1},
    'non-int count': {
      'videos': '1',
      'notes': 0,
      'practice': 0,
      'quiz': 0,
      'practice_min': 10,
      'homework_size': 20,
      'quiz_size': 12,
    },
    'negative count': {
      'videos': -1,
      'notes': 0,
      'practice': 0,
      'quiz': 0,
      'practice_min': 10,
      'homework_size': 20,
      'quiz_size': 12,
    },
  }.entries) {
    test('CRS-02: malformed readiness (${bad.key}) throws FormatException', () {
      final topic = Map<String, Object?>.of(
        (((treeJson['units']! as List).first as Map)['topics']! as List).first
            as Map<String, Object?>,
      )..['readiness'] = bad.value;
      expect(
        () => courseTreeFromJson({
          ...treeJson,
          'units': [
            {
              'id': 'u1',
              'title': 'Algebra',
              'sort': 1,
              'in_use': true,
              'topics': [topic],
            },
          ],
        }),
        throwsFormatException,
      );
    });
  }
  test('C-1: parses unpublished teacher course', () {
    final course = teacherCourseFromJson(coursesJson.last);
    expect(course.id, 'c2');
    expect(course.slug, 'est');
    expect(course.isPublished, isFalse);
  });
  for (final invalid in <Map<String, Object?>>[
    {},
    {...treeJson, 'course': null},
    {...treeJson, 'units': null},
    {
      ...treeJson,
      'units': [
        {'id': 12},
      ],
    },
  ]) {
    test('C-1: malformed tree throws FormatException $invalid', () {
      expect(() => courseTreeFromJson(invalid), throwsFormatException);
    });
  }
}
