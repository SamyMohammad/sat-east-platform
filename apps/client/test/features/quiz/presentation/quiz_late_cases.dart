part of 'quiz_cubit_test.dart';

void _lateCases() {
  group('QuizCubit late answers', () {
    late _Harness h;
    setUp(() => h = _Harness());
    tearDown(() => h.close());

    const refused = Failure<SaveOutcome>(AppError(ErrorCodes.deadlinePassed));

    LateAnswers lost() => (h.cubit.state as QuizSubmitted).lost;

    test('MCK-01: answers refused after the deadline are counted', () async {
      await h.cubit.start('topic');
      h.cubit.select('A');
      await _settle();
      h.repo.onSave = (_) async => const Failure(_network);
      h.cubit
        ..next()
        ..sprChanged('4');
      await _settle();
      h.repo.onSave = (_) async => refused;
      await h.tick(const Duration(minutes: 21));
      await _settle();
      expect(lost(), const LateAnswers(saved: 1, notArrived: 1));
    });

    test('MCK-01: a late change keeps the earlier answer', () async {
      await h.cubit.start('topic');
      h.cubit.select('A');
      await _settle();
      h.repo.onSave = (_) async => refused;
      h.cubit.select('B');
      await _settle();
      expect(lost(), const LateAnswers(saved: 1, outdated: 1));
    });

    test(
      'MCK-01: answers still unsent at a time-up submit are counted',
      () async {
        h.repo.onSave = (_) async => const Failure(_network);
        await h.cubit.start('topic');
        h.cubit.select('A');
        await _settle();
        await h.tick(const Duration(minutes: 21));
        await _settle();
        expect(lost(), const LateAnswers(notArrived: 1));
      },
    );

    test('MCK-01: nothing is reported when every answer arrived', () async {
      await h.cubit.start('topic');
      h.cubit.select('A');
      await _settle();
      await h.tick(const Duration(minutes: 21));
      await _settle();
      expect(lost(), LateAnswers.none);
    });

    test('MCK-01: the count starts again with the next attempt', () async {
      h.repo.onSave = (_) async => refused;
      await h.cubit.start('topic');
      h.cubit.select('A');
      await _settle();
      expect(lost().notArrived, 1);
      h.repo.onSave = null;
      await h.cubit.start('topic');
      await h.cubit.submit();
      expect(lost(), LateAnswers.none);
    });

    test('MCK-01: unsaved follows the save queue', () async {
      final save = Completer<Result<SaveOutcome>>();
      h.repo.onSave = (_) => save.future;
      await h.cubit.start('topic');
      expect(h.running.unsaved, isFalse);
      h.cubit.select('A');
      expect(h.running.unsaved, isTrue);
      save.complete(const Success(SaveOutcome.saved));
      await _settle();
      expect(h.running.unsaved, isFalse);
    });
  });
}
