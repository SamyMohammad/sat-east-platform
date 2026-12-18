import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_filter.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_topic.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_unit.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';

export 'builder_filter.dart';
export 'builder_subtopic.dart';
export 'builder_topic.dart';
export 'builder_unit.dart';
export 'teacher_course.dart';

class CourseTree extends Equatable {
  CourseTree({
    required this.courseId,
    required this.title,
    required this.code,
    required List<BuilderUnit> units,
  }) : units = List.unmodifiable(units);
  final String courseId;
  final String title;
  final String code;
  final List<BuilderUnit> units;

  /// Every topic in course order.
  List<BuilderTopic> get topics => [for (final u in units) ...u.topics];

  int get topicCount => units.fold(0, (sum, u) => sum + u.topics.length);

  /// Topics whose five steps are all ready.
  int get readyCount =>
      topics.where((t) => t.readiness?.isComplete ?? false).length;

  /// Published topics with a short step, in course order.
  List<BuilderTopic> get attentionTopics =>
      topics.where((t) => t.needsAttention).toList();

  Map<BuilderFilter, int> get filterCounts => {
    for (final f in BuilderFilter.values) f: topics.where(f.matches).length,
  };

  BuilderTopic? topicById(String id) {
    for (final topic in topics) {
      if (topic.id == id) return topic;
    }
    return null;
  }

  /// Topics of [unitId] that pass [filter], in order.
  List<BuilderTopic> visibleTopics(String unitId, BuilderFilter filter) {
    for (final unit in units) {
      if (unit.id == unitId) {
        return unit.topics.where(filter.matches).toList();
      }
    }
    return const [];
  }

  /// The "1.2" style number of a unit, topic or subtopic, from its place in
  /// the full (unfiltered) tree.
  String? codeOf(NodeKind kind, String id) {
    for (var u = 0; u < units.length; u++) {
      if (kind == NodeKind.unit && units[u].id == id) return '${u + 1}';
      final topics = units[u].topics;
      for (var t = 0; t < topics.length; t++) {
        if (kind == NodeKind.topic && topics[t].id == id) {
          return '${u + 1}.${t + 1}';
        }
        final subs = topics[t].subtopics;
        for (var s = 0; s < subs.length; s++) {
          if (kind == NodeKind.subtopic && subs[s].id == id) {
            return '${u + 1}.${t + 1}.${s + 1}';
          }
        }
      }
    }
    return null;
  }

  /// Place of a node among its siblings, or null for an unknown node.
  ({int index, int count})? position(NodeKind kind, String id) {
    final parent = parentOf(kind, id);
    final ids = parent == null ? null : childIds(kind, parent);
    final index = ids?.indexOf(id) ?? -1;
    return index < 0 ? null : (index: index, count: ids!.length);
  }

  String? parentOf(NodeKind kind, String id) {
    for (final unit in units) {
      if (kind == NodeKind.unit && unit.id == id) {
        return courseId;
      }
      for (final topic in unit.topics) {
        if (kind == NodeKind.topic && topic.id == id) {
          return unit.id;
        }
        if (kind == NodeKind.subtopic &&
            topic.subtopics.any((s) => s.id == id)) {
          return topic.id;
        }
      }
    }
    return null;
  }

  List<String>? childIds(NodeKind kind, String parentId) {
    if (kind == NodeKind.unit) {
      return parentId == courseId ? units.map((u) => u.id).toList() : null;
    }
    for (final unit in units) {
      if (kind == NodeKind.topic && unit.id == parentId) {
        return unit.topics.map((t) => t.id).toList();
      }
      for (final topic in unit.topics) {
        if (kind == NodeKind.subtopic && topic.id == parentId) {
          return topic.subtopics.map((s) => s.id).toList();
        }
      }
    }
    return null;
  }

  CourseTree? reordered(NodeKind kind, String parentId, List<String> ids) {
    final current = childIds(kind, parentId);
    if (current == null ||
        current.length != ids.length ||
        ids.toSet().length != ids.length ||
        !current.toSet().containsAll(ids)) {
      return null;
    }
    final positions = {for (var i = 0; i < ids.length; i++) ids[i]: i + 1};
    final next = units.map((unit) {
      if (kind == NodeKind.unit) {
        return unit.copyWith(sort: positions[unit.id]);
      }
      if (kind == NodeKind.topic && unit.id == parentId) {
        final topics =
            unit.topics.map((t) => t.copyWith(sort: positions[t.id])).toList()
              ..sort((a, b) => a.sort.compareTo(b.sort));
        return unit.copyWith(topics: topics);
      }
      if (kind == NodeKind.subtopic) {
        return unit.copyWith(
          topics: unit.topics.map((topic) {
            if (topic.id != parentId) {
              return topic;
            }
            final subtopics =
                topic.subtopics
                    .map((s) => s.withSort(positions[s.id]!))
                    .toList()
                  ..sort((a, b) => a.sort.compareTo(b.sort));
            return topic.copyWith(subtopics: subtopics);
          }).toList(),
        );
      }
      return unit;
    }).toList();
    if (kind == NodeKind.unit) {
      next.sort((a, b) => a.sort.compareTo(b.sort));
    }
    return CourseTree(
      courseId: courseId,
      title: title,
      code: code,
      units: next,
    );
  }

  @override
  List<Object?> get props => [courseId, title, code, units];
}
