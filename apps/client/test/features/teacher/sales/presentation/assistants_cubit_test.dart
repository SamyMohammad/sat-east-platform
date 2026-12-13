import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_state.dart';

import '../sales_fixtures.dart';

void main() {
  late FakeSalesRepository repo;
  late AssistantsCubit cubit;
  setUp(() {
    repo = FakeSalesRepository()
      ..assistants = [assistant(), assistant(id: 'u2', email: 'b@x.co')];
    cubit = AssistantsCubit(repo);
  });
  tearDown(() => cubit.close());

  test('ADM-08: starts loading', () {
    expect(cubit.state.phase, AssistantsPhase.loading);
  });

  test('ADM-08: load lists the assistants', () async {
    await cubit.load();
    expect(cubit.state.phase, AssistantsPhase.loaded);
    expect(cubit.state.assistants.map((a) => a.userId), ['u1', 'u2']);
  });

  test('ADM-08: load failure emits the error and retry recovers', () async {
    repo.assistantsError = const AppError(ErrorCodes.forbidden);
    await cubit.load();
    expect(cubit.state.phase, AssistantsPhase.error);
    expect(cubit.state.error?.code, ErrorCodes.forbidden);
    repo.assistantsError = null;
    await cubit.load();
    expect(cubit.state.phase, AssistantsPhase.loaded);
  });

  test('ADM-08: add trims the email, refreshes and reports success', () async {
    await cubit.load();
    repo.assistants = [
      ...repo.assistants,
      assistant(id: 'u3', email: 'n@x.co'),
    ];
    final added = await cubit.add('  n@x.co ');
    expect(added, isTrue);
    expect(repo.assistantSets.single, ('n@x.co', true));
    expect(cubit.state.assistants, hasLength(3));
    expect(cubit.state.adding, isFalse);
    expect(cubit.state.addError, isNull);
    expect(cubit.state.outcome?.kind, AssistantOutcomeKind.added);
  });

  test('ADM-08: add shows adding while the call runs', () async {
    await cubit.load();
    repo.setAssistantGate = Completer();
    final pending = cubit.add('n@x.co');
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.adding, isTrue);
    expect(cubit.state.busy, isTrue);
    expect(await cubit.add('other@x.co'), isFalse);
    expect(repo.assistantSets, hasLength(1));
    repo.setAssistantGate!.complete(const Success(null));
    expect(await pending, isTrue);
  });

  for (final text in ['', 'not-an-email', 'a@b']) {
    test('ADM-08: add rejects "$text" without a call', () async {
      await cubit.load();
      expect(await cubit.add(text), isFalse);
      expect(repo.assistantSets, isEmpty);
      expect(cubit.state.addError?.code, ErrorCodes.invalidInput);
    });
  }

  for (final code in [ErrorCodes.studentNotFound, ErrorCodes.forbidden]) {
    test('ADM-08: add failure $code shows under the field', () async {
      await cubit.load();
      repo.setAssistantResult = Failure(AppError(code));
      expect(await cubit.add('n@x.co'), isFalse);
      expect(cubit.state.addError?.code, code);
      expect(cubit.state.adding, isFalse);
      expect(cubit.state.outcome, isNull);
      expect(cubit.state.assistants, hasLength(2));
    });
  }

  test('ADM-08: a new add clears the previous add error', () async {
    await cubit.load();
    repo.setAssistantResult = const Failure(
      AppError(ErrorCodes.studentNotFound),
    );
    await cubit.add('n@x.co');
    repo.setAssistantResult = const Success(null);
    await cubit.add('n@x.co');
    expect(cubit.state.addError, isNull);
  });

  test('ADM-08: add before the list loaded does nothing', () async {
    expect(await cubit.add('n@x.co'), isFalse);
    expect(repo.assistantSets, isEmpty);
  });

  test('ADM-08: remove sends enabled false and drops the row', () async {
    await cubit.load();
    repo.assistants = [assistant(id: 'u2', email: 'b@x.co')];
    await cubit.remove(assistant());
    expect(repo.assistantSets.single, ('omar@example.com', false));
    expect(cubit.state.assistants.map((a) => a.userId), ['u2']);
    expect(cubit.state.removingId, isNull);
    expect(cubit.state.outcome?.kind, AssistantOutcomeKind.removed);
  });

  test('ADM-08: remove shows which row is being removed', () async {
    await cubit.load();
    repo.setAssistantGate = Completer();
    final pending = cubit.remove(assistant());
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.removingId, 'u1');
    expect(cubit.state.busy, isTrue);
    await cubit.remove(assistant(id: 'u2', email: 'b@x.co'));
    expect(repo.assistantSets, hasLength(1));
    repo.setAssistantGate!.complete(const Success(null));
    await pending;
  });

  test('ADM-08: remove failure keeps the row and announces it', () async {
    await cubit.load();
    repo.setAssistantResult = const Failure(AppError(ErrorCodes.network));
    await cubit.remove(assistant());
    expect(cubit.state.assistants, hasLength(2));
    expect(cubit.state.removingId, isNull);
    expect(cubit.state.outcome?.kind, AssistantOutcomeKind.removeFailed);
    expect(cubit.state.outcome?.error?.code, ErrorCodes.network);
  });

  test('ADM-08: every outcome is a distinct event', () async {
    await cubit.load();
    await cubit.remove(assistant());
    final first = cubit.state.outcome;
    await cubit.remove(assistant(id: 'u2', email: 'b@x.co'));
    expect(cubit.state.outcome, isNot(first));
  });

  test(
    'ADM-08: a failed refresh after a change keeps the local list',
    () async {
      await cubit.load();
      repo.assistantsError = const AppError(ErrorCodes.network);
      await cubit.remove(assistant());
      expect(cubit.state.phase, AssistantsPhase.loaded);
      expect(cubit.state.assistants.map((a) => a.userId), ['u2']);
    },
  );

  test('ADM-08: closing mid-call does not emit', () async {
    await cubit.load();
    repo.setAssistantGate = Completer();
    final pending = cubit.add('n@x.co');
    await Future<void>.delayed(Duration.zero);
    await cubit.close();
    repo.setAssistantGate!.complete(const Success(null));
    expect(await pending, isFalse);
  });
}
