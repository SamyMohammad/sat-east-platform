import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';

TopicReadiness r({
  int videos = 1,
  int notes = 1,
  int practice = 10,
  int quiz = 12,
  int practiceMin = 10,
  int homeworkSize = 20,
  int quizSize = 12,
}) => TopicReadiness(
  videos: videos,
  notes: notes,
  practice: practice,
  quiz: quiz,
  practiceMin: practiceMin,
  homeworkSize: homeworkSize,
  quizSize: quizSize,
);

void main() {
  group('CRS-02: video and notes never block', () {
    test('ready with one asset, below target with none', () {
      expect(r().level(TopicStep.video), StepLevel.ready);
      expect(r(videos: 3).level(TopicStep.video), StepLevel.ready);
      expect(r(videos: 0).level(TopicStep.video), StepLevel.belowTarget);
      expect(r().level(TopicStep.notes), StepLevel.ready);
      expect(r(notes: 0).level(TopicStep.notes), StepLevel.belowTarget);
    });
    test('missing assets are never in blockingSteps', () {
      final readiness = r(videos: 0, notes: 0, practice: 20);
      expect(readiness.blockingSteps, isEmpty);
      expect(readiness.shortSteps, [TopicStep.video, TopicStep.notes]);
    });
  });

  group('CRS-02: practice carries the gate', () {
    test('ready at exactly practice_min', () {
      expect(r().level(TopicStep.practice), StepLevel.ready);
      expect(r(practice: 11).level(TopicStep.practice), StepLevel.ready);
    });
    test('blocks students one under practice_min, including zero', () {
      expect(
        r(practice: 9).level(TopicStep.practice),
        StepLevel.blocksStudents,
      );
      expect(
        r(practice: 4).level(TopicStep.practice),
        StepLevel.blocksStudents,
      );
      expect(
        r(practice: 0).level(TopicStep.practice),
        StepLevel.blocksStudents,
      );
    });
    test('practice_min = 0 is always ready', () {
      final readiness = r(practice: 0, practiceMin: 0);
      expect(readiness.level(TopicStep.practice), StepLevel.ready);
      expect(readiness.blockingSteps, isEmpty);
    });
  });

  group('CRS-02: homework draws from practice and never blocks alone', () {
    test('ready at exactly homework_size', () {
      expect(r(practice: 20).level(TopicStep.homework), StepLevel.ready);
    });
    test('below target under homework_size, including zero', () {
      expect(r(practice: 19).level(TopicStep.homework), StepLevel.belowTarget);
      expect(r(practice: 0).level(TopicStep.homework), StepLevel.belowTarget);
    });
    test('never blocksStudents', () {
      for (final p in [0, 5, 9, 10, 19, 20, 40]) {
        expect(
          r(practice: p).level(TopicStep.homework),
          isNot(StepLevel.blocksStudents),
        );
      }
    });
  });

  group('CRS-02: quiz', () {
    test('ready at exactly quiz_size', () {
      expect(r().level(TopicStep.quiz), StepLevel.ready);
      expect(r(quiz: 13).level(TopicStep.quiz), StepLevel.ready);
    });
    test('below target for 1..quiz_size-1', () {
      expect(r(quiz: 1).level(TopicStep.quiz), StepLevel.belowTarget);
      expect(r(quiz: 11).level(TopicStep.quiz), StepLevel.belowTarget);
    });
    test('blocks students at zero', () {
      expect(r(quiz: 0).level(TopicStep.quiz), StepLevel.blocksStudents);
    });
    test('quiz_size = 0 is ready even with an empty pool', () {
      expect(r(quiz: 0, quizSize: 0).level(TopicStep.quiz), StepLevel.ready);
    });
  });

  group('CRS-02: summaries', () {
    test('a fully ready topic is complete', () {
      final readiness = r(practice: 20);
      expect(readiness.stepsReady, 5);
      expect(readiness.isComplete, isTrue);
      expect(readiness.blockingSteps, isEmpty);
      expect(readiness.shortSteps, isEmpty);
    });
    test('canvas topic 1.4: practice 4/10 blocks, homework and quiz below', () {
      final readiness = r(practice: 4, quiz: 3);
      expect(readiness.stepsReady, 2);
      expect(readiness.isComplete, isFalse);
      expect(readiness.blockingSteps, [TopicStep.practice]);
      expect(readiness.shortSteps, [TopicStep.homework, TopicStep.quiz]);
    });
    test('an empty topic blocks at practice and quiz, in step order', () {
      final readiness = r(videos: 0, notes: 0, practice: 0, quiz: 0);
      expect(readiness.stepsReady, 0);
      expect(readiness.blockingSteps, [TopicStep.practice, TopicStep.quiz]);
      expect(readiness.shortSteps, [
        TopicStep.video,
        TopicStep.notes,
        TopicStep.homework,
      ]);
    });
  });

  group('CRS-02: gap', () {
    test('questions still needed per step, never negative', () {
      final readiness = r(videos: 0, notes: 2, practice: 4, quiz: 6);
      expect(readiness.gap(TopicStep.video), 1);
      expect(readiness.gap(TopicStep.notes), 0);
      expect(readiness.gap(TopicStep.practice), 6);
      expect(readiness.gap(TopicStep.homework), 16);
      expect(readiness.gap(TopicStep.quiz), 6);
      expect(r(practice: 50, quiz: 50).gap(TopicStep.practice), 0);
      expect(r(practice: 50, quiz: 50).gap(TopicStep.homework), 0);
      expect(r(practice: 50, quiz: 50).gap(TopicStep.quiz), 0);
    });
  });

  test('CRS-02: value equality', () {
    expect(r(), r());
    expect(r(), isNot(r(practice: 9)));
  });

  group('CRS-02: count and target per step', () {
    test('homework reports the practice pool against its own size', () {
      final readiness = r(videos: 2, notes: 3, practice: 7, quiz: 5);
      expect(TopicStep.values.map(readiness.count), [2, 3, 7, 7, 5]);
      expect(TopicStep.values.map(readiness.target), [1, 1, 10, 20, 12]);
    });
  });
}
