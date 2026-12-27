import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/video/video_provider.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_video.dart';
import 'package:sat_east_client/features/video/domain/services/next_step.dart';

TopicVideo _video(String id, {bool done = false}) => TopicVideo(
  assetId: id,
  title: id,
  durationS: 60,
  provider: VideoProvider.r2Hls,
  pct: done ? 100 : 0,
  lastPositionS: 0,
  done: done,
);

TopicDetail _topic({
  List<TopicVideo> videos = const [],
  bool videoDone = true,
  List<TopicNote> notes = const [],
  int practiceCount = 0,
  bool staffPreview = false,
}) => TopicDetail(
  id: 't',
  title: 'T',
  sortLabel: '1',
  status: TopicStatus.open,
  practiceCount: practiceCount,
  practiceMin: 10,
  quiz: const QuizAvailable(),
  videos: videos,
  videoDone: videoDone,
  notes: notes,
  notesDone: notes.isEmpty,
  staffPreview: staffPreview,
);

void main() {
  const note = TopicNote(assetId: 'n', title: 'N');

  test('LRN-02: another unwatched video comes first', () {
    final step = stepAfterVideo(
      _topic(
        videos: [_video('a', done: true), _video('b')],
        videoDone: false,
      ),
      'a',
    );
    expect((step! as VideoStep).video.assetId, 'b');
  });
  test('LRN-02: the same video again is no next step', () {
    final topic = _topic(videos: [_video('a')], videoDone: false);
    expect(stepAfterVideo(topic, 'a'), isNull);
  });
  test('LRN-02: then the notes, then practice', () {
    expect(stepAfterVideo(_topic(notes: [note]), 'a'), isA<NotesStep>());
    expect(stepAfterVideo(_topic(), 'a'), isA<PracticeStep>());
  });
  test('LRN-02: a preview or later steps go back to the topic', () {
    expect(stepAfterVideo(_topic(staffPreview: true), 'a'), isNull);
    expect(stepAfterVideo(_topic(practiceCount: 10), 'a'), isNull);
  });
}
