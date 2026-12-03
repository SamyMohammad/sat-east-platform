import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_copy.dart';
import 'package:sat_east_client/features/course_map/presentation/course_map_marks.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart'
    show QuizAvailable;
import 'package:sat_east_client/features/topic/domain/entities/topic_homework.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_note.dart';

import '../../topic/domain/current_step_test.dart' as fixtures;
import '../course_map_fixtures.dart';

void main() {
  test('LRN-01: the continue topic is current, other open topics are open', () {
    expect(
      topicMarkOf(openMapTopic, continueMapTopic),
      TopicMark.current,
    );
    expect(topicMarkOf(openMapTopic, null), TopicMark.open);
    expect(topicMarkOf(completedMapTopic, null), TopicMark.passed);
    expect(topicMarkOf(lockedMapTopic, null), TopicMark.locked);
  });

  test('LRN-01: the rail fills to the passed share of the unit', () {
    expect(
      railFraction(
        const MapUnit(
          title: 'Algebra',
          topics: [completedMapTopic, openMapTopic, lockedMapTopic],
        ),
      ),
      1 / 3,
    );
    expect(railFraction(const MapUnit(title: null, topics: [])), 0);
  });

  test('LRN-01: passed status shows the best score when there is one', () {
    expect(CourseMapCopy.passed(92), 'Passed · 92%');
    expect(CourseMapCopy.passed(null), 'Passed');
  });

  test('LRN-01: in-progress line names the step out of the total', () {
    expect(
      CourseMapCopy.inProgress(const PracticeStep(6, 10)),
      'In progress · step 3 of ${CurrentStep.total}',
    );
    expect(CourseMapCopy.inProgress(null), 'In progress');
  });

  test('LRN-01: step line names the current step', () {
    final steps = <CurrentStep, String>{
      VideoStep(fixtures.video('v', 10)): 'Lesson video',
      const NotesStep(TopicNote(assetId: 'n', title: 'Notes')): 'Notes',
      const PracticeStep(6, 10): 'Practice · 6 of 10 done',
      const HomeworkStep(TopicHomework(state: HomeworkState.available)):
          'Homework',
      const QuizStep(QuizAvailable()): 'Quiz',
    };
    for (final MapEntry(key: step, value: line) in steps.entries) {
      expect(CourseMapCopy.stepLine(step), line);
    }
  });

  test('LRN-01: lock line and progress copy', () {
    expect(CourseMapCopy.lockLine('Systems'), 'Pass the Systems quiz to open');
    expect(CourseMapCopy.progress(3, 5), '3 of 5 topics passed');
    expect(CourseMapCopy.headCount(9, 40), '9/40');
  });
}
