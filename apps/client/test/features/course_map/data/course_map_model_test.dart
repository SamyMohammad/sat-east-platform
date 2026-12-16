import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/course_map/data/models/course_map_model.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';

Map<String, Object?> _topic(
  String id, {
  String status = 'open',
  String sortLabel = '1.1',
  Object? lockedReason,
  Object? afterTitle,
}) => {
  'id': id,
  'slug': 's-$id',
  'title': 'T $id',
  'sort_label': sortLabel,
  'is_free_preview': false,
  'status': status,
  'locked_reason': lockedReason,
  'after_title': afterTitle,
};

Map<String, Object?> _json({Object? cont, List<Object?>? units}) => {
  'course': {'id': 'c1', 'slug': 'sat-math', 'title': 'SAT Math'},
  'continue': cont,
  'units':
      units ??
      [
        {
          'title': 'Algebra',
          'topics': [
            _topic('t1', status: 'completed'),
            _topic(
              't2',
              status: 'locked',
              sortLabel: '2.1',
              lockedReason: 'previous_quiz',
              afterTitle: 'A',
            ),
          ],
        },
        {
          'title': null,
          'topics': [_topic('t3', sortLabel: '3')],
        },
      ],
};

void main() {
  test('staff_preview: parses access staff and is_draft', () {
    final json = _json(
      units: [
        {
          'title': 'U',
          'topics': [
            _topic('t1')..['is_draft'] = true,
            _topic('t2'),
          ],
        },
      ],
    )..['access'] = 'staff';
    final map = courseMapFromJson(json);
    expect(map.access, CourseAccess.staff);
    expect(map.units.single.topics.map((t) => t.isDraft), [true, false]);
  });

  test('staff_preview: a mistyped is_draft is malformed', () {
    final json = _json(
      units: [
        {
          'title': 'U',
          'topics': [_topic('t1')..['is_draft'] = 'yes'],
        },
      ],
    );
    expect(() => courseMapFromJson(json), throwsFormatException);
  });

  test('LRN-01: parses best_score_pct', () {
    final json = _json(
      units: [
        {
          'title': 'U',
          'topics': [
            _topic('t1', status: 'completed')..['best_score_pct'] = 90,
            _topic('t2')..['best_score_pct'] = 66.67,
            _topic('t3')..['best_score_pct'] = null,
          ],
        },
      ],
    );

    final topics = courseMapFromJson(json).units.single.topics;

    expect(topics.map((t) => t.bestScorePct), [90, 67, null]);
  });
  test('LRN-01: missing best_score_pct key is null for older servers', () {
    final topics = courseMapFromJson(_json()).units.first.topics;

    expect(topics.map((t) => t.bestScorePct), everyElement(isNull));
  });
  test('CRS-06: parses access preview', () {
    expect(
      courseMapFromJson(_json()..['access'] = 'preview').access,
      CourseAccess.preview,
    );
  });
  test('CRS-06: parses access preview with key absent defaults to full', () {
    expect(courseMapFromJson(_json()).access, CourseAccess.full);
  });
  test('CRS-06: parses needs_access lock reason', () {
    final json = _json(
      units: [
        {
          'title': null,
          'topics': [
            _topic('t1', status: 'locked', lockedReason: 'needs_access'),
          ],
        },
      ],
    );
    expect(
      courseMapFromJson(json).units.single.topics.single.lockReason,
      const NeedsAccess(),
    );
  });
  test(
    'CRS-06: parses needs_access lock reason with key absent defaults to null',
    () {
      final topic = _topic('t1')..remove('locked_reason');
      expect(
        courseMapFromJson(
          _json(
            units: [
              {
                'title': null,
                'topics': [topic],
              },
            ],
          ),
        ).units.single.topics.single.lockReason,
        isNull,
      );
    },
  );
  for (final invalid in [null, 'other', 1]) {
    test('CRS-06: rejects malformed access $invalid', () {
      expect(
        () => courseMapFromJson(_json()..['access'] = invalid),
        throwsFormatException,
      );
    });
  }

  group('L-1: courseMapFromJson', () {
    test('L-1: parses the spec example', () {
      final map = courseMapFromJson(
        _json(
          cont: {
            'topic_id': 't3',
            'slug': 's-t3',
            'title': 'T t3',
            'unit_title': null,
          },
        ),
      );

      expect(map.courseId, 'c1');
      expect(map.slug, 'sat-math');
      expect(map.title, 'SAT Math');
      expect(map.continueTopic?.topicId, 't3');
      expect(map.continueTopic?.unitTitle, isNull);
      expect(map.units, hasLength(2));
      expect(map.units[0].title, 'Algebra');
      expect(map.units[1].title, isNull);
      final topics = map.units[0].topics;
      expect(topics[0].status, TopicStatus.completed);
      expect(topics[0].lockReason, isNull);
      expect(topics[1].status, TopicStatus.locked);
      expect(topics[1].sortLabel, '2.1');
      expect(topics[1].lockReason, const PreviousQuiz('A'));
      expect(map.units[1].topics.single.status, TopicStatus.open);
    });

    test('L-1: continue null gives null continueTopic', () {
      expect(courseMapFromJson(_json()).continueTopic, isNull);
    });

    test('L-1: unknown status throws FormatException', () {
      final json = _json(
        units: [
          {
            'title': null,
            'topics': [_topic('t1', status: 'weird')],
          },
        ],
      );
      expect(() => courseMapFromJson(json), throwsFormatException);
    });

    test('L-1: previous_quiz without after_title throws FormatException', () {
      final json = _json(
        units: [
          {
            'title': null,
            'topics': [
              _topic('t1', status: 'locked', lockedReason: 'previous_quiz'),
            ],
          },
        ],
      );
      expect(() => courseMapFromJson(json), throwsFormatException);
    });

    test('L-1: missing course throws FormatException', () {
      final json = _json()..remove('course');
      expect(() => courseMapFromJson(json), throwsFormatException);
    });
  });
}
