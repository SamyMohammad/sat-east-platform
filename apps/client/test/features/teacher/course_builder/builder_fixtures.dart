import 'dart:convert';

import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/data/models/course_builder_models.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/repositories/course_builder_repository.dart';

const List<Map<String, Object?>> coursesJson = [
  {
    'id': 'c1',
    'code': 'SAT',
    'title': 'SAT Math',
    'slug': 'sat',
    'is_published': true,
  },
  {
    'id': 'c2',
    'code': 'EST',
    'title': 'EST Math',
    'slug': 'est',
    'is_published': false,
  },
];
const treeJson = <String, Object?>{
  'course': {'id': 'c1', 'title': 'SAT Math', 'code': 'SAT'},
  'units': [
    {
      'id': 'u1',
      'title': 'Algebra',
      'sort': 1,
      'in_use': true,
      'topics': [
        {
          'id': 't1',
          'title': 'Linear equations',
          'slug': 'linear',
          'sort': 1,
          'is_published': false,
          'is_free_preview': false,
          'subtopic_count': 2,
          'in_use': true,
          'readiness': {
            'videos': 1,
            'notes': 0,
            'practice': 4,
            'quiz': 0,
            'practice_min': 10,
            'homework_size': 20,
            'quiz_size': 12,
          },
          'subtopics': [
            {'id': 's1', 'title': 'Basics', 'sort': 1, 'in_use': false},
            {'id': 's2', 'title': 'Algebra', 'sort': 2, 'in_use': false},
          ],
        },
        {
          'id': 't2',
          'title': 'Quadratics',
          'slug': 'quadratics',
          'sort': 2,
          'is_published': true,
          'is_free_preview': true,
          'subtopic_count': 0,
          'in_use': false,
          'readiness': {
            'videos': 2,
            'notes': 1,
            'practice': 20,
            'quiz': 12,
            'practice_min': 10,
            'homework_size': 20,
            'quiz_size': 12,
          },
          'subtopics': <Map<String, Object?>>[],
        },
      ],
    },
    {
      'id': 'u2',
      'title': 'Geometry',
      'sort': 2,
      'in_use': false,
      'topics': <Map<String, Object?>>[],
    },
  ],
};
final CourseTree builderTree = courseTreeFromJson(treeJson);

/// A copy of [treeJson] with the given changes: another course id, t1
/// published, t2 left out, or t1's readiness replaced.
CourseTree builderTreeVariant({
  String courseId = 'c1',
  bool t1Published = false,
  bool dropT2 = false,
  Map<String, Object?>? t1Readiness,
}) {
  final json = jsonDecode(jsonEncode(treeJson)) as Map<String, Object?>;
  (json['course']! as Map<String, Object?>)['id'] = courseId;
  final units = json['units']! as List<Object?>;
  final topics =
      (units.first! as Map<String, Object?>)['topics']! as List<Object?>;
  final t1 = topics.first! as Map<String, Object?>;
  t1['is_published'] = t1Published;
  if (t1Readiness != null) t1['readiness'] = t1Readiness;
  if (dropT2) topics.removeLast();
  return courseTreeFromJson(json);
}

/// t1's readiness with every step ready.
const completeReadiness = <String, Object?>{
  'videos': 1,
  'notes': 1,
  'practice': 20,
  'quiz': 12,
  'practice_min': 10,
  'homework_size': 20,
  'quiz_size': 12,
};
final List<TeacherCourse> builderCourses = coursesJson
    .map(teacherCourseFromJson)
    .toList();

class FakeBuilderRepository implements CourseBuilderRepository {
  Result<List<TeacherCourse>> courses = Success(builderCourses);
  Result<CourseTree> tree = Success(builderTree);
  Result<String> write = const Success('new-id');
  Result<void> mutation = const Success(null);
  Result<TopicFlags> flags = const Success((
    isPublished: true,
    isFreePreview: false,
  ));
  Future<Result<void>>? pending;
  Future<Result<CourseTree>>? pendingTree;
  void Function()? onTree;
  final calls = <(String, Map<String, Object?>)>[];

  @override
  Future<Result<List<TeacherCourse>>> listCourses() async {
    calls.add(('list', {}));
    return courses;
  }

  @override
  Future<Result<CourseTree>> getTree(String courseId) {
    calls.add(('tree', {'courseId': courseId}));
    onTree?.call();
    return pendingTree ?? Future.value(tree);
  }

  @override
  Future<Result<String>> upsertUnit({
    required String courseId,
    required String title,
    String? id,
  }) async {
    calls.add(('unit', {'id': id, 'parent': courseId, 'title': title}));
    return write;
  }

  @override
  Future<Result<String>> upsertTopic({
    required String unitId,
    required String title,
    String? id,
  }) async {
    calls.add(('topic', {'id': id, 'parent': unitId, 'title': title}));
    return write;
  }

  @override
  Future<Result<String>> upsertSubtopic({
    required String topicId,
    required String title,
    String? id,
  }) async {
    calls.add(('subtopic', {'id': id, 'parent': topicId, 'title': title}));
    return write;
  }

  @override
  Future<Result<void>> reorder(
    NodeKind kind,
    String parentId,
    List<String> ids,
  ) {
    calls.add(('reorder', {'kind': kind.name, 'parent': parentId, 'ids': ids}));
    return pending ?? Future.value(mutation);
  }

  @override
  Future<Result<void>> delete(NodeKind kind, String id) async {
    calls.add(('delete', {'kind': kind.name, 'id': id}));
    return mutation;
  }

  @override
  Future<Result<TopicFlags>> setFlags(
    String id, {
    bool? isPublished,
    bool? isFreePreview,
  }) async {
    calls.add((
      'flags',
      {'id': id, 'published': isPublished, 'preview': isFreePreview},
    ));
    return flags;
  }
}
