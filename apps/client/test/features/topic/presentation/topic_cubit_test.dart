import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/topic/domain/entities/topic_detail.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_cubit.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_state.dart';

import '../topic_fixture.dart';

class _Repository extends Mock implements TopicRepository {}

TopicDetail _cooldownTopic(DateTime availableAt, {bool passed = false}) =>
    TopicDetail(
      id: 't1',
      title: 'Linear equations',
      sortLabel: '1.1',
      status: TopicStatus.open,
      practiceCount: 10,
      practiceMin: 10,
      quiz: QuizCooldown(availableAt: availableAt, passed: passed),
    );

void main() {
  testWidgets(
    'PRC-03: failed cooldown refresh keeps content and backs off',
    (tester) async {
      final repository = _Repository();
      var now = DateTime.utc(2026, 12, 27, 12);
      final cooldown = _cooldownTopic(now.add(const Duration(minutes: 1)));
      var calls = 0;
      when(() => repository.getTopic('t1')).thenAnswer(
        (_) async => switch (++calls) {
          1 => Success(cooldown),
          2 || 3 => const Failure<TopicDetail>(AppError(ErrorCodes.network)),
          _ => const Success(topicFixture),
        },
      );
      final cubit = TopicCubit(repository, now: () => now);
      await cubit.load('t1');

      Future<void> advance(Duration duration) async {
        now = now.add(duration);
        await tester.pump(duration);
      }

      await advance(const Duration(minutes: 1));
      expect(calls, 2);
      expect(cubit.state, TopicLoaded(cooldown));
      await advance(const Duration(seconds: 29));
      expect(calls, 2);
      await advance(const Duration(seconds: 1));
      expect(calls, 3);
      expect(cubit.state, TopicLoaded(cooldown));
      await advance(const Duration(seconds: 59));
      expect(calls, 3);
      await advance(const Duration(seconds: 1));
      expect(calls, 4);
      expect(cubit.state, const TopicLoaded(topicFixture));
      await cubit.close();
    },
  );

  testWidgets('PRC-03: a passed retake reloads at its cooldown end', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    final availableAt = now.add(const Duration(minutes: 1));
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(_cooldownTopic(availableAt, passed: true)),
    );
    final cubit = TopicCubit(repository, now: () => now);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    now = availableAt;
    await tester.pump(const Duration(minutes: 1));
    verify(() => repository.getTopic('t1')).called(1);
    await cubit.close();
  });

  testWidgets('PRC-03: an early device clock backs off while still cooling', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    var availableAt = now.add(const Duration(minutes: 1));
    var calls = 0;
    when(() => repository.getTopic('t1')).thenAnswer((_) async {
      calls++;
      return Success(_cooldownTopic(availableAt));
    });
    final cubit = TopicCubit(repository, now: () => now);
    await cubit.load('t1');

    Future<void> advance(Duration duration) async {
      now = now.add(duration);
      await tester.pump(duration);
    }

    Future<void> expectReloadAfter(int seconds) async {
      final before = calls;
      await advance(Duration(seconds: seconds - 1));
      expect(calls, before, reason: 'early, before $seconds s');
      await advance(const Duration(seconds: 1));
      expect(calls, before + 1, reason: 'due after $seconds s');
    }

    for (final seconds in [60, 30, 60, 120, 240, 240]) {
      await expectReloadAfter(seconds);
    }
    // A new deadline starts the delays again.
    availableAt = now.add(const Duration(minutes: 10));
    await expectReloadAfter(240);
    // 10 minutes from when it was set, 4 of them already gone.
    await expectReloadAfter(360);
    await expectReloadAfter(30);
    await cubit.close();
  });

  for (final code in [
    ErrorCodes.accessExpired,
    ErrorCodes.notEnrolled,
    ErrorCodes.topicLocked,
    ErrorCodes.deviceRevoked,
    ErrorCodes.notAuthenticated,
  ]) {
    testWidgets('PRC-03: $code on resume replaces the topic', (tester) async {
      final repository = _Repository();
      var now = DateTime.utc(2026, 12, 27, 12);
      when(
        () => repository.getTopic('t1'),
      ).thenAnswer((_) async => const Success(topicFixture));
      final cubit = TopicCubit(repository, now: () => now);
      await cubit.load('t1');
      when(
        () => repository.getTopic('t1'),
      ).thenAnswer((_) async => Failure(AppError(code)));

      cubit.setAppActive(active: false);
      now = now.add(const Duration(minutes: 5));
      cubit.setAppActive(active: true);
      await tester.pump();

      expect(cubit.state, TopicFailed(AppError(code)));
      await cubit.close();
    });

    testWidgets('PRC-03: $code on a cooldown reload stops retrying', (
      tester,
    ) async {
      final repository = _Repository();
      var now = DateTime.utc(2026, 12, 27, 12);
      final availableAt = now.add(const Duration(minutes: 1));
      when(
        () => repository.getTopic('t1'),
      ).thenAnswer((_) async => Success(_cooldownTopic(availableAt)));
      final cubit = TopicCubit(repository, now: () => now);
      await cubit.load('t1');
      verify(() => repository.getTopic('t1')).called(1);
      when(
        () => repository.getTopic('t1'),
      ).thenAnswer((_) async => Failure(AppError(code)));

      now = availableAt;
      await tester.pump(const Duration(minutes: 1));
      expect(cubit.state, TopicFailed(AppError(code)));
      verify(() => repository.getTopic('t1')).called(1);
      now = now.add(const Duration(minutes: 10));
      await tester.pump(const Duration(minutes: 10));
      verifyNever(() => repository.getTopic('t1'));
      await cubit.close();
    });
  }

  testWidgets('PRC-03: close cancels a pending cooldown retry', (tester) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    final deadline = now.add(const Duration(minutes: 1));
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => Success(_cooldownTopic(deadline)));
    final cubit = TopicCubit(repository, now: () => now);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    now = deadline;
    await tester.pump(const Duration(minutes: 1));
    verify(() => repository.getTopic('t1')).called(1);
    await cubit.close();
    now = now.add(const Duration(minutes: 10));
    await tester.pump(const Duration(minutes: 10));
    verifyNever(() => repository.getTopic('t1'));
  });

  testWidgets('PRC-03: a failed resume keeps content until the next resume', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Success(topicFixture));
    final cubit = TopicCubit(repository, now: () => now);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));

    cubit.setAppActive(active: false);
    now = now.add(const Duration(minutes: 5));
    cubit.setAppActive(active: true);
    await tester.pump();
    verify(() => repository.getTopic('t1')).called(1);
    expect(cubit.state, const TopicLoaded(topicFixture));
    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(minutes: 5));
    verifyNever(() => repository.getTopic('t1'));

    cubit.setAppActive(active: false);
    now = now.add(const Duration(minutes: 5));
    cubit.setAppActive(active: true);
    await tester.pump();
    verify(() => repository.getTopic('t1')).called(1);
    await cubit.close();
  });

  test('PRC-03: a manual refresh still exposes its failure', () async {
    final repository = _Repository();
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Success(topicFixture));
    final cubit = TopicCubit(repository);
    await cubit.load('t1');
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.network)));
    await cubit.load('t1');
    expect(cubit.state, const TopicFailed(AppError(ErrorCodes.network)));
    await cubit.close();
  });

  testWidgets('PRC-03: cooldown reloads at the deadline and backs off', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    final availableAt = now.add(const Duration(minutes: 2));
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(
        TopicDetail(
          id: 't1',
          title: 'Topic',
          sortLabel: '1',
          status: TopicStatus.open,
          practiceCount: 10,
          practiceMin: 10,
          quiz: QuizCooldown(availableAt: availableAt),
        ),
      ),
    );
    final cubit = TopicCubit(repository, now: () => now);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    now = availableAt.subtract(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 119));
    verifyNever(() => repository.getTopic('t1'));
    now = availableAt;
    await tester.pump(const Duration(seconds: 1));
    verify(() => repository.getTopic('t1')).called(1);
    now = now.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 5));
    verifyNever(() => repository.getTopic('t1'));
    await cubit.close();
    await tester.pump(const Duration(minutes: 1));
    verifyNever(() => repository.getTopic('t1'));
  });

  testWidgets('PRC-03: a cooldown deadline does not reload a hidden topic', (
    tester,
  ) async {
    final repository = _Repository();
    final now = DateTime.utc(2026, 12, 27, 12);
    when(() => repository.getTopic('t1')).thenAnswer(
      (_) async => Success(
        TopicDetail(
          id: 't1',
          title: 'Topic',
          sortLabel: '1',
          status: TopicStatus.open,
          practiceCount: 10,
          practiceMin: 10,
          quiz: QuizCooldown(availableAt: now.add(const Duration(minutes: 1))),
        ),
      ),
    );
    final cubit = TopicCubit(repository, now: () => now)
      ..setRefreshVisibility(() => false);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    await tester.pump(const Duration(minutes: 1));
    verifyNever(() => repository.getTopic('t1'));
    await cubit.close();
  });

  testWidgets('PRC-03: resume refreshes only a visible topic after time away', (
    tester,
  ) async {
    final repository = _Repository();
    var now = DateTime.utc(2026, 12, 27, 12);
    var visible = false;
    when(
      () => repository.getTopic('t1'),
    ).thenAnswer((_) async => const Success(topicFixture));
    final cubit = TopicCubit(repository, now: () => now)
      ..setRefreshVisibility(() => visible);
    await cubit.load('t1');
    verify(() => repository.getTopic('t1')).called(1);
    cubit.setAppActive(active: false);
    now = now.add(const Duration(minutes: 5));
    cubit.setAppActive(active: true);
    await tester.pump();
    verifyNever(() => repository.getTopic('t1'));
    visible = true;
    cubit.setAppActive(active: false);
    now = now.add(const Duration(minutes: 1));
    cubit.setAppActive(active: true);
    await tester.pump();
    verifyNever(() => repository.getTopic('t1'));
    cubit.setAppActive(active: false);
    now = now.add(const Duration(minutes: 5));
    cubit.setAppActive(active: true);
    await tester.pump();
    verify(() => repository.getTopic('t1')).called(1);
    await cubit.close();
  });

  late _Repository repository;
  setUp(() => repository = _Repository());

  blocTest<TopicCubit, TopicState>(
    'PRC-03: load emits loading and server topic',
    build: () {
      when(
        () => repository.getTopic('t1'),
      ).thenAnswer((_) async => const Success(topicFixture));
      return TopicCubit(repository);
    },
    act: (cubit) => cubit.load('t1'),
    expect: () => [const TopicLoading(), const TopicLoaded(topicFixture)],
  );

  for (final code in [
    ErrorCodes.topicLocked,
    ErrorCodes.accessExpired,
    ErrorCodes.notEnrolled,
    ErrorCodes.invalidInput,
    ErrorCodes.network,
    ErrorCodes.internal,
  ]) {
    blocTest<TopicCubit, TopicState>(
      'PRC-03: load propagates $code',
      build: () {
        when(
          () => repository.getTopic('t1'),
        ).thenAnswer((_) async => Failure(AppError(code)));
        return TopicCubit(repository);
      },
      act: (cubit) => cubit.load('t1'),
      expect: () => [const TopicLoading(), TopicFailed(AppError(code))],
    );
  }

  test('PRC-03: close during load emits no late success', () async {
    final response = Completer<Result<TopicDetail>>();
    when(() => repository.getTopic('t1')).thenAnswer((_) => response.future);
    final cubit = TopicCubit(repository);
    final pending = cubit.load('t1');
    await cubit.close();
    response.complete(const Success(topicFixture));
    await expectLater(pending, completes);
  });

  test('PRC-03: a stale response cannot replace the latest load', () async {
    final first = Completer<Result<TopicDetail>>();
    when(() => repository.getTopic('first')).thenAnswer((_) => first.future);
    when(
      () => repository.getTopic('second'),
    ).thenAnswer((_) async => const Failure(AppError(ErrorCodes.topicLocked)));
    final cubit = TopicCubit(repository);
    addTearDown(cubit.close);
    final pending = cubit.load('first');
    await cubit.load('second');
    first.complete(const Success(topicFixture));
    await pending;
    expect(cubit.state, const TopicFailed(AppError(ErrorCodes.topicLocked)));
  });
}
