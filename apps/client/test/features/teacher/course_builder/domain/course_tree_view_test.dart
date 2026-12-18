import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/course_builder/data/models/course_builder_models.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/node_kind.dart';

import '../builder_fixtures.dart';

void main() {
  group('CRS-02: tree view helpers', () {
    test('counts topics and fully ready topics', () {
      expect(builderTree.topicCount, 2);
      expect(builderTree.readyCount, 1);
    });
    test('filterCounts match each filter', () {
      expect(builderTree.filterCounts, {
        BuilderFilter.all: 2,
        BuilderFilter.needsContent: 1,
        BuilderFilter.drafts: 1,
      });
    });
    test('visibleTopics filters inside one unit', () {
      List<String> ids(String unit, BuilderFilter f) =>
          builderTree.visibleTopics(unit, f).map((t) => t.id).toList();
      expect(ids('u1', BuilderFilter.all), ['t1', 't2']);
      expect(ids('u1', BuilderFilter.needsContent), ['t1']);
      expect(ids('u1', BuilderFilter.drafts), ['t1']);
      expect(ids('u2', BuilderFilter.all), isEmpty);
      expect(ids('nope', BuilderFilter.all), isEmpty);
    });
    test('attentionTopics are published and incomplete only', () {
      expect(builderTree.attentionTopics, isEmpty);
      final live = builderTreeVariant(t1Published: true);
      expect(live.attentionTopics.map((t) => t.id), ['t1']);
      final complete = builderTreeVariant(
        t1Published: true,
        t1Readiness: completeReadiness,
      );
      expect(complete.attentionTopics, isEmpty);
    });
    test('a topic without readiness is neither ready nor flagged', () {
      final json = {
        ...treeJson,
        'units': [
          {
            'id': 'u1',
            'title': 'A',
            'sort': 1,
            'in_use': false,
            'topics': [
              {
                'id': 'x',
                'title': 'X',
                'slug': 'x',
                'sort': 1,
                'is_published': true,
                'is_free_preview': false,
                'subtopic_count': 0,
                'in_use': false,
                'subtopics': <Map<String, Object?>>[],
              },
            ],
          },
        ],
      };
      final tree = courseTreeFromJson(json);
      expect(tree.readyCount, 0);
      expect(tree.attentionTopics, isEmpty);
      expect(tree.filterCounts[BuilderFilter.needsContent], 0);
    });
    test('codeOf numbers nodes from the unfiltered tree', () {
      expect(builderTree.codeOf(NodeKind.unit, 'u2'), '2');
      expect(builderTree.codeOf(NodeKind.topic, 't2'), '1.2');
      expect(builderTree.codeOf(NodeKind.subtopic, 's2'), '1.1.2');
      expect(builderTree.codeOf(NodeKind.topic, 'nope'), isNull);
    });
    test('position reports the index among siblings', () {
      expect(builderTree.position(NodeKind.topic, 't2'), (index: 1, count: 2));
      expect(builderTree.position(NodeKind.unit, 'u1'), (index: 0, count: 2));
      expect(builderTree.position(NodeKind.topic, 'nope'), isNull);
    });
  });
}
