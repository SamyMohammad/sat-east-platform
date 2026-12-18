import 'package:sat_east_client/features/teacher/course_builder/domain/entities/topic_readiness.dart';

/// English copy for the readiness views. The levels, counts and gaps come
/// from [TopicReadiness]; this file only words them.

String pluralize(int n, String one, [String? many]) =>
    n == 1 ? '1 $one' : '$n ${many ?? '${one}s'}';

String stepName(TopicStep step) => switch (step) {
  TopicStep.video => 'Video',
  TopicStep.notes => 'Notes',
  TopicStep.practice => 'Practice',
  TopicStep.homework => 'Homework',
  TopicStep.quiz => 'Quiz',
};

String stepLevelLabel(TopicStep step, StepLevel level) =>
    '${stepName(step)} ${switch (level) {
      StepLevel.ready => 'ready',
      StepLevel.belowTarget => 'below target',
      StepLevel.blocksStudents => 'blocks students',
    }}';

/// "None" for a missing video or notes, otherwise "4/10".
String stepCellText(TopicReadiness r, TopicStep step) => switch (step) {
  TopicStep.video || TopicStep.notes => 'None',
  _ => '${r.count(step)}/${r.target(step)}',
};

String stepsReadyText(TopicReadiness r) =>
    '${r.stepsReady} of ${TopicStep.values.length} steps ready';

String subtitleText(int topicCount, int readyCount) =>
    '${pluralize(topicCount, 'topic')}, $readyCount fully ready. '
    'Students follow this order.';

String stepNote(TopicReadiness r, TopicStep step) {
  final ready = r.level(step) == StepLevel.ready;
  final count = r.count(step);
  final target = r.target(step);
  final pool = step == TopicStep.homework ? ' \u00b7 drawn from practice' : '';
  return switch (step) {
    TopicStep.video =>
      ready ? '${pluralize(count, 'video')} ready' : 'No video yet',
    TopicStep.notes =>
      ready ? '${pluralize(count, 'document')} ready' : 'No notes yet',
    TopicStep.practice || TopicStep.quiz => switch (r.level(step)) {
      StepLevel.ready => '$count published',
      StepLevel.belowTarget => '$count of $target published',
      StepLevel.blocksStudents =>
        count == 0
            ? 'None published \u00b7 blocks students'
            : '$count of $target published \u00b7 blocks students',
    },
    TopicStep.homework =>
      ready ? '$count published$pool' : '$count of $target published$pool',
  };
}

String stepAction(TopicReadiness r, TopicStep step) {
  final ready = r.level(step) == StepLevel.ready;
  final gap = r.gap(step);
  return switch (step) {
    TopicStep.video || TopicStep.notes => ready ? 'Open' : 'Upload',
    TopicStep.homework => ready ? 'View' : 'Add $gap to practice',
    TopicStep.practice || TopicStep.quiz => ready ? 'View' : 'Add $gap more',
  };
}

String _names(List<TopicStep> steps) {
  final names = steps.map((s) => stepName(s).toLowerCase()).toList();
  if (names.length <= 1) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} '
      'and ${names.last}';
}

String _capitalized(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

String _stopReason(TopicReadiness r, TopicStep step) => r.count(step) == 0
    ? 'it has no published questions yet'
    : 'it has only ${r.count(step)} of ${r.target(step)} '
          'required questions';

String readinessSummary(TopicReadiness r) {
  if (r.isComplete) {
    return 'Everything is in place. A student can go from the video to the '
        'quiz without a gap.';
  }
  final blocking = r.blockingSteps;
  final head = blocking.isNotEmpty
      ? 'Students would stop at ${stepName(blocking.first)}: '
            '${_stopReason(r, blocking.first)}.'
      : 'Nothing blocks students, but ${_names(r.shortSteps)} '
            '${r.shortSteps.length > 1 ? 'are' : 'is'} shorter than planned.';
  return '$head ${stepsReadyText(r)}.';
}

String publishWarningTitle(TopicReadiness r) => r.blockingSteps.isNotEmpty
    ? 'Students would get stuck at ${stepName(r.blockingSteps.first)}'
    : 'Some steps are shorter than planned';

String publishWarningBody(TopicReadiness r) {
  final blocking = r.blockingSteps;
  final short = r.shortSteps;
  return [
    if (blocking.isNotEmpty)
      'Blocks students: ${blocking.map(stepName).join(', ')}.',
    if (short.isNotEmpty) 'Below target: ${short.map(stepName).join(', ')}.',
    'You can publish now and add the rest later.',
  ].join(' ');
}

String attentionMessage(
  String code,
  String title,
  TopicReadiness r,
  int others,
) {
  final blocking = r.blockingSteps;
  final detail = blocking.isNotEmpty
      ? 'Students stop at ${stepName(blocking.first)}.'
      : '${_capitalized(_names(r.shortSteps))} '
            '${r.shortSteps.length > 1 ? 'are' : 'is'} below target.';
  final more = others > 0
      ? ' And ${pluralize(others, 'other topic')} too.'
      : '';
  return '$code $title is live with gaps. $detail$more';
}
