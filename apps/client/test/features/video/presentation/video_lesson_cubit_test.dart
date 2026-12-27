import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';

class _Topics extends Mock implements TopicRepository {}

const _topic = TopicDetail(
  id: 't',
  title: 'Linear equations',
  sortLabel: '1.1',
  status: TopicStatus.open,
  practiceCount: 0,
  practiceMin: 10,
  quiz: QuizAvailable(),
);

void main() {
  late _Topics topics;
  late VideoLessonCubit cubit;
  setUp(() {
    topics = _Topics();
    cubit = VideoLessonCubit(topics);
  });
  tearDown(() => cubit.close());

  test('LRN-02: load gives the topic', () async {
    when(
      () => topics.getTopic('t'),
    ).thenAnswer((_) async => const Success(_topic));
    await cubit.load('t');
    expect(cubit.state, _topic);
  });

  test('LRN-02: a failed reload keeps the topic it had', () async {
    when(
      () => topics.getTopic('t'),
    ).thenAnswer((_) async => const Success(_topic));
    await cubit.load('t');
    when(
      () => topics.getTopic('t'),
    ).thenAnswer((_) async => const Failure(AppError('network')));
    await cubit.load('t');
    expect(cubit.state, _topic);
  });

  test('LRN-02: an answer after close is ignored', () async {
    when(
      () => topics.getTopic('t'),
    ).thenAnswer((_) async => const Success(_topic));
    final loading = cubit.load('t');
    await cubit.close();
    await loading;
    expect(cubit.state, isNull);
  });
}
