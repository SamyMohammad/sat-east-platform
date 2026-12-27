import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/attempts/answer_save_queue.dart';
import 'package:sat_east_client/core/attempts/save_outcome.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';

void main() {
  test('MCK-01: a change made after saving stopped is recorded', () async {
    final queue = AnswerSaveQueue(
      clientSeq: 0,
      now: () => DateTime.utc(2026, 12, 27),
      isActive: () => true,
      save: (_, _) async => const Failure<SaveOutcome>(
        AppError(ErrorCodes.invalidInput),
      ),
      onError: (_) {},
      onDeadlinePassed: () {},
    )..enqueue('q1');
    await pumpEventQueue();
    expect(queue.isStopped, isTrue);

    queue.enqueue('q2');

    expect(queue.unaccepted, {'q1', 'q2'});
  });
}
