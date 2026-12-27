import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';

/// What the video page can send a student to after [assetId] ends: another
/// video, the notes or practice. Null when only the topic page can say.
CurrentStep? stepAfterVideo(TopicDetail topic, String assetId) =>
    switch (currentStepOf(topic)) {
      final VideoStep step when step.video.assetId != assetId => step,
      final NotesStep step => step,
      // A teacher's preview has no practice.
      final PracticeStep step when !topic.staffPreview => step,
      _ => null,
    };
