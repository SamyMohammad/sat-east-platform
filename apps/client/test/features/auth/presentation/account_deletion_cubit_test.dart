import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/auth/domain/entities/account_deletion_status.dart';
import 'package:sat_east_client/features/auth/domain/repositories/account_deletion_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_state.dart';

class _Repo extends Mock implements AccountDeletionRepository {}

final _when = DateTime.utc(2026, 12, 23);
const _network = AppError(ErrorCodes.network);
const _idle = AccountDeletionLoaded(graceDays: 7);
final _scheduled = AccountDeletionLoaded(graceDays: 7, scheduledFor: _when);

void main() {
  late _Repo repo;
  setUp(() => repo = _Repo());
  AccountDeletionCubit build() => AccountDeletionCubit(repo);

  group('A5: load', () {
    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: load emits the status',
      setUp: () => when(repo.status).thenAnswer(
        (_) async => Success(
          AccountDeletionStatus(graceDays: 7, scheduledFor: _when),
        ),
      ),
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [const AccountDeletionLoading(), _scheduled],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: load failure emits a load error',
      setUp: () => when(
        repo.status,
      ).thenAnswer((_) async => const Failure(_network)),
      build: build,
      act: (cubit) => cubit.load(),
      expect: () => [
        const AccountDeletionLoading(),
        const AccountDeletionLoadError(_network),
      ],
    );
  });

  group('A5: request', () {
    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: request schedules the deletion',
      setUp: () => when(
        () => repo.request('Secret-1'),
      ).thenAnswer((_) async => Success(_when)),
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => [
        const AccountDeletionLoaded(graceDays: 7, busy: true),
        _scheduled,
      ],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a wrong password shows the error and stays unscheduled',
      setUp: () => when(() => repo.request('nope')).thenAnswer(
        (_) async => const Failure(AppError(ErrorCodes.wrongPassword)),
      ),
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('nope'),
      expect: () => [
        const AccountDeletionLoaded(graceDays: 7, busy: true),
        const AccountDeletionLoaded(
          graceDays: 7,
          error: AppError(ErrorCodes.wrongPassword),
        ),
      ],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: an empty password is ignored',
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request(''),
      expect: () => const <AccountDeletionState>[],
      verify: (_) => verifyNever(() => repo.request(any())),
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: request is ignored while already scheduled',
      build: build,
      seed: () => _scheduled,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => const <AccountDeletionState>[],
      verify: (_) => verifyNever(() => repo.request(any())),
    );
  });

  group('A5: cancel', () {
    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: cancel clears the scheduled date',
      setUp: () => when(
        repo.cancel,
      ).thenAnswer((_) async => const Success<void>(null)),
      build: build,
      seed: () => _scheduled,
      act: (cubit) => cubit.cancel(),
      expect: () => [
        AccountDeletionLoaded(graceDays: 7, scheduledFor: _when, busy: true),
        _idle,
      ],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a failed cancel keeps the date and shows the error',
      setUp: () {
        when(
          repo.cancel,
        ).thenAnswer((_) async => const Failure<void>(_network));
        when(repo.status).thenAnswer((_) async => const Failure(_network));
      },
      build: build,
      seed: () => _scheduled,
      act: (cubit) => cubit.cancel(),
      expect: () => [
        AccountDeletionLoaded(graceDays: 7, scheduledFor: _when, busy: true),
        AccountDeletionLoaded(
          graceDays: 7,
          scheduledFor: _when,
          error: _network,
        ),
      ],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: cancel is ignored when nothing is scheduled',
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.cancel(),
      expect: () => const <AccountDeletionState>[],
      verify: (_) => verifyNever(repo.cancel),
    );
  });

  group('A5: a lost response', () {
    void lostRequest(DateTime? server) {
      when(
        () => repo.request('Secret-1'),
      ).thenAnswer((_) async => const Failure(_network));
      when(repo.status).thenAnswer(
        (_) async => Success(
          AccountDeletionStatus(graceDays: 7, scheduledFor: server),
        ),
      );
    }

    void lostCancel(DateTime? server) {
      when(
        repo.cancel,
      ).thenAnswer((_) async => const Failure<void>(_network));
      when(repo.status).thenAnswer(
        (_) async => Success(
          AccountDeletionStatus(graceDays: 7, scheduledFor: server),
        ),
      );
    }

    const busy = AccountDeletionLoaded(graceDays: 7, busy: true);
    const failed = AccountDeletionLoaded(graceDays: 7, error: _network);

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a request the server did take shows as scheduled',
      setUp: () => lostRequest(_when),
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => [busy, _scheduled],
      verify: (_) => verify(repo.status).called(1),
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a request the server did not take keeps the error',
      setUp: () => lostRequest(null),
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => [busy, failed],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: an unreadable status leaves the outcome unknown',
      setUp: () {
        lostRequest(null);
        when(repo.status).thenAnswer((_) async => const Failure(_network));
      },
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => [busy, const AccountDeletionLoadError(_network)],
      verify: (_) => verify(repo.status).called(1),
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a gateway failure re-reads the status too',
      setUp: () {
        lostRequest(_when);
        when(() => repo.request('Secret-1')).thenAnswer(
          (_) async => const Failure(AppError(ErrorCodes.internal)),
        );
      },
      build: build,
      seed: () => _idle,
      act: (cubit) => cubit.request('Secret-1'),
      expect: () => [busy, _scheduled],
    );

    blocTest<AccountDeletionCubit, AccountDeletionState>(
      'A5: a cancel the server did take shows as unscheduled',
      setUp: () => lostCancel(null),
      build: build,
      seed: () => _scheduled,
      act: (cubit) => cubit.cancel(),
      expect: () => [
        AccountDeletionLoaded(graceDays: 7, scheduledFor: _when, busy: true),
        _idle,
      ],
    );
  });

  blocTest<AccountDeletionCubit, AccountDeletionState>(
    'ENT-11: a reopened dialog starts without the old error',
    build: () => AccountDeletionCubit(repo),
    seed: () => const AccountDeletionLoaded(
      graceDays: 7,
      error: AppError(ErrorCodes.wrongPassword),
    ),
    act: (c) => c.dismissError(),
    expect: () => [const AccountDeletionLoaded(graceDays: 7)],
  );
}
