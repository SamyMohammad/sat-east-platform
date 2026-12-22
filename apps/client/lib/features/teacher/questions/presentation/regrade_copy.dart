import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';

/// GRD-04 copy for the question editor's regrade banner and dialog.
abstract final class RegradeCopy {
  static const action = 'Regrade';
  static const cancel = 'Cancel';
  static const reload = 'Reload';
  static const retry = 'Retry';
  static const dialogTitle = 'Regrade submitted attempts?';
  static const dialogBody =
      'Marks only go up, and a regrade cannot be undone. Do not regrade if '
      'you reordered the choices or rewrote the question: answers are '
      'stored by choice letter, so students would be graded against the '
      'wrong choice.';
  static const running = 'Regrading submitted attempts\u2026';
  static const nothingLeft = 'Nothing left to regrade for this question.';
  static const changed =
      'This question changed since this check. Reload to see the latest.';
  static const previewFailed =
      "Couldn't check which attempts this key would change. Try again.";
  static const regradeFailed =
      "Couldn't confirm the regrade. Check again before regrading.";

  static String preview(RegradePreview p) {
    final gain =
        '${p.students} ${p.students == 1 ? 'student' : 'students'} would '
        'gain marks with this key.';
    return p.newPasses == 0
        ? gain
        : '$gain ${p.newPasses} would pass the quiz.';
  }

  static String done(RegradeResult r) {
    if (r.attempts == 0) return nothingLeft;
    final students =
        '${r.students} ${r.students == 1 ? 'student' : 'students'}';
    final attempts =
        '${r.attempts} ${r.attempts == 1 ? 'attempt' : 'attempts'}';
    final base = 'Regraded $attempts for $students.';
    return r.newPasses == 0
        ? base
        : '$base ${r.newPasses} now ${r.newPasses == 1 ? 'passes' : 'pass'} '
              'the quiz.';
  }
}
