import 'package:sat_east_client/features/teacher/course_builder/domain/entities/builder_topic.dart';

/// Which topics the builder tree lists.
enum BuilderFilter {
  all,
  needsContent,
  drafts;

  bool matches(BuilderTopic topic) => switch (this) {
    all => true,
    needsContent => topic.needsContent,
    drafts => !topic.isPublished,
  };
}
