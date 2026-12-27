import 'package:equatable/equatable.dart';

/// What became of the answers of one attempt whose time ran out: what the
/// server holds, and what it never accepted (MISS-01).
final class LateAnswers extends Equatable {
  const LateAnswers({this.saved = 0, this.notArrived = 0, this.outdated = 0});

  /// Compares what is on screen with what the server accepted. [accepted]
  /// holds the last non-blank value the server took per question;
  /// [unaccepted] the questions with a change it never took.
  factory LateAnswers.from({
    required Map<String, String> accepted,
    required Map<String, String?> local,
    required Set<String> unaccepted,
  }) {
    var notArrived = 0;
    var outdated = 0;
    for (final id in unaccepted) {
      final held = accepted[id];
      final shown = local[id]?.trim() ?? '';
      if (held == null) {
        if (shown.isNotEmpty) notArrived++;
      } else if (held.trim() != shown) {
        outdated++;
      }
    }
    if (notArrived == 0 && outdated == 0) return none;
    return LateAnswers(
      saved: accepted.length,
      notArrived: notArrived,
      outdated: outdated,
    );
  }

  static const none = LateAnswers();

  /// Questions the server holds an answer for.
  final int saved;

  /// Questions answered on screen that the server holds no answer for.
  final int notArrived;

  /// Questions whose later change is missing: the earlier answer counts.
  final int outdated;

  bool get isEmpty => notArrived == 0 && outdated == 0;

  @override
  List<Object?> get props => [saved, notArrived, outdated];
}

/// Records what the server accepted for [questionId] (null or blank: nothing).
void recordAccepted(
  Map<String, String> accepted,
  String questionId,
  String? answer,
) {
  if (answer == null || answer.trim().isEmpty) {
    accepted.remove(questionId);
  } else {
    accepted[questionId] = answer;
  }
}
