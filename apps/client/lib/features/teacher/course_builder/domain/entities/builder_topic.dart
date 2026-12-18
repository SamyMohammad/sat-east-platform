import 'package:equatable/equatable.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_subtopic.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';

class BuilderTopic extends Equatable {
  BuilderTopic({
    required this.id,
    required this.title,
    required this.slug,
    required this.sort,
    required this.isPublished,
    required this.isFreePreview,
    required this.subtopicCount,
    required this.inUse,
    required List<BuilderSubtopic> subtopics,
    this.readiness,
  }) : subtopics = List.unmodifiable(subtopics);
  final String id;
  final String title;
  final String slug;
  final int sort;
  final bool isPublished;
  final bool isFreePreview;
  final int subtopicCount;
  final bool inUse;
  final List<BuilderSubtopic> subtopics;

  /// Null when the server response carries no `readiness` key.
  final TopicReadiness? readiness;

  /// True when the server reported readiness and a step is short. A topic
  /// without readiness data is never flagged.
  bool get needsContent => readiness != null && !readiness!.isComplete;

  /// Published to students while a step is short: the builder's attention
  /// banner lists these.
  bool get needsAttention => isPublished && needsContent;

  BuilderTopic copyWith({int? sort, List<BuilderSubtopic>? subtopics}) =>
      BuilderTopic(
        id: id,
        title: title,
        slug: slug,
        sort: sort ?? this.sort,
        isPublished: isPublished,
        isFreePreview: isFreePreview,
        subtopicCount: subtopicCount,
        inUse: inUse,
        subtopics: subtopics ?? this.subtopics,
        readiness: readiness,
      );
  @override
  List<Object?> get props => [
    id,
    title,
    slug,
    sort,
    isPublished,
    isFreePreview,
    subtopicCount,
    inUse,
    subtopics,
    readiness,
  ];
}
