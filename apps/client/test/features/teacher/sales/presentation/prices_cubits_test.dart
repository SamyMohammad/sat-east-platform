import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/transfer_details.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_state.dart';

import '../sales_fixtures.dart';

void main() {
  late FakeSalesRepository repo;
  setUp(() => repo = FakeSalesRepository());

  group('CoursePricesCubit', () {
    late CoursePricesCubit cubit;
    setUp(() {
      cubit = CoursePricesCubit(repo);
      repo.prices = [coursePrice(), coursePrice(id: 'c2', amount: null)];
    });
    tearDown(() => cubit.close());

    test('ADM-05: starts loading', () {
      expect(cubit.state.phase, PricesPhase.loading);
    });

    test('ADM-05: load lists every course', () async {
      await cubit.load();
      expect(cubit.state.phase, PricesPhase.loaded);
      expect(cubit.state.prices.map((p) => p.courseId), ['c1', 'c2']);
    });

    test('ADM-05: load failure emits the error and retry recovers', () async {
      repo.pricesError = const AppError(ErrorCodes.network);
      await cubit.load();
      expect(cubit.state.phase, PricesPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
      repo.pricesError = null;
      await cubit.load();
      expect(cubit.state.phase, PricesPhase.loaded);
      expect(cubit.state.error, isNull);
    });

    test('ADM-05: load does nothing once closed', () async {
      final closed = CoursePricesCubit(repo);
      await closed.close();
      await closed.load();
      expect(repo.pricesCalls, 0);
    });

    test('ADM-05: closing while loading does not emit', () async {
      repo.pricesGate = Completer();
      final pending = cubit.load();
      await cubit.close();
      repo.pricesGate!.complete(Success(repo.prices));
      await expectLater(pending, completes);
    });

    test('ADM-05: savePrice sends whole pounds as minor units', () async {
      await cubit.load();
      repo.prices = [coursePrice(amount: 150000), coursePrice(id: 'c2')];
      await cubit.savePrice('c1', ' 1500 ');
      expect(repo.priceSets.single, ('c1', 150000));
      expect(cubit.state.savedCount, 1);
      expect(cubit.state.rowOf('c1').saving, isFalse);
      expect(cubit.state.rowOf('c1').error, isNull);
      expect(
        cubit.state.prices.firstWhere((p) => p.courseId == 'c1').amountMinor,
        150000,
      );
    });

    test('ADM-05: savePrice on an unpriced course sets EGP', () async {
      repo.prices = [coursePrice(id: 'c2', amount: null)];
      await cubit.load();
      await cubit.savePrice('c2', '300');
      expect(repo.priceSets.single, ('c2', 30000));
    });

    test('ADM-05: savePrice shows saving while the call runs', () async {
      await cubit.load();
      repo.setPriceGate = Completer();
      final pending = cubit.savePrice('c1', '10');
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.rowOf('c1').saving, isTrue);
      expect(cubit.state.rowOf('c2').saving, isFalse);
      repo.setPriceGate!.complete(const Success(null));
      await pending;
      expect(cubit.state.rowOf('c1').saving, isFalse);
    });

    test('ADM-05: a second save of the same row is ignored', () async {
      await cubit.load();
      repo.setPriceGate = Completer();
      final first = cubit.savePrice('c1', '10');
      await Future<void>.delayed(Duration.zero);
      await cubit.savePrice('c1', '20');
      expect(repo.priceSets, hasLength(1));
      repo.setPriceGate!.complete(const Success(null));
      await first;
    });

    for (final text in ['', '0', '-3', '12.5', 'abc', '99999999']) {
      test('ADM-05: savePrice rejects "$text" without a call', () async {
        await cubit.load();
        await cubit.savePrice('c1', text);
        expect(repo.priceSets, isEmpty);
        expect(cubit.state.rowOf('c1').error?.code, ErrorCodes.invalidInput);
        expect(cubit.state.savedCount, 0);
      });
    }

    test('ADM-05: a server failure shows on that row only', () async {
      await cubit.load();
      repo.setPriceResult = const Failure(AppError(ErrorCodes.forbidden));
      await cubit.savePrice('c1', '10');
      expect(cubit.state.rowOf('c1').error?.code, ErrorCodes.forbidden);
      expect(cubit.state.rowOf('c1').saving, isFalse);
      expect(cubit.state.rowOf('c2').error, isNull);
      expect(cubit.state.savedCount, 0);
      expect(
        cubit.state.prices.first.amountMinor,
        120000,
        reason: 'the list is unchanged',
      );
    });

    test('ADM-05: a later success clears the row error', () async {
      await cubit.load();
      repo.setPriceResult = const Failure(AppError(ErrorCodes.network));
      await cubit.savePrice('c1', '10');
      repo.setPriceResult = const Success(null);
      await cubit.savePrice('c1', '10');
      expect(cubit.state.rowOf('c1').error, isNull);
      expect(cubit.state.savedCount, 1);
    });

    test('ADM-05: a failed refresh keeps the local update', () async {
      await cubit.load();
      repo.pricesError = const AppError(ErrorCodes.network);
      await cubit.savePrice('c1', '10');
      expect(cubit.state.phase, PricesPhase.loaded);
      expect(cubit.state.prices.first.amountMinor, 1000);
    });

    test('ADM-05: savePrice before the list loaded does nothing', () async {
      await cubit.savePrice('c1', '10');
      expect(repo.priceSets, isEmpty);
    });
  });

  group('TransferDetailsCubit', () {
    late TransferDetailsCubit cubit;
    setUp(() {
      cubit = TransferDetailsCubit(repo);
      repo.transfer = sampleTransfer;
    });
    tearDown(() => cubit.close());

    test('ADM-05: load fills saved and draft', () async {
      await cubit.load();
      expect(cubit.state.phase, TransferPhase.loaded);
      expect(cubit.state.saved, sampleTransfer);
      expect(cubit.state.draft, sampleTransfer);
      expect(cubit.state.isDirty, isFalse);
      expect(cubit.state.canSave, isFalse);
    });

    test('ADM-05: load failure emits the error and retry recovers', () async {
      repo.transferError = const AppError(ErrorCodes.network);
      await cubit.load();
      expect(cubit.state.phase, TransferPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
      repo.transferError = null;
      await cubit.load();
      expect(cubit.state.phase, TransferPhase.loaded);
      expect(cubit.state.error, isNull);
    });

    test('ADM-05: closing while loading does not emit', () async {
      repo.transferGate = Completer();
      final pending = cubit.load();
      await cubit.close();
      repo.transferGate!.complete(const Success(TransferDetails.empty));
      await expectLater(pending, completes);
    });

    test('ADM-05: edit makes the draft dirty and savable', () async {
      await cubit.load();
      cubit.edit(TransferField.walletNumber, '01099999999');
      expect(cubit.state.draft.wallet.number, '01099999999');
      expect(cubit.state.isDirty, isTrue);
      expect(cubit.state.canSave, isTrue);
    });

    test('ADM-05: editing back to the saved value is not dirty', () async {
      await cubit.load();
      cubit
        ..edit(TransferField.walletNumber, 'x')
        ..edit(TransferField.walletNumber, '01012345678');
      expect(cubit.state.isDirty, isFalse);
    });

    test('ADM-05: edit before load is ignored', () {
      cubit.edit(TransferField.walletNumber, 'x');
      expect(cubit.state.draft, TransferDetails.empty);
    });

    test('ADM-05: a value over 100 characters blocks saving', () async {
      await cubit.load();
      cubit.edit(TransferField.instapayIpa, 'x' * 101);
      expect(cubit.state.isValid, isFalse);
      expect(cubit.state.canSave, isFalse);
      await cubit.save();
      expect(repo.transferSaves, isEmpty);
    });

    test(
      'ADM-05: discard restores the saved values and bumps the form',
      () async {
        await cubit.load();
        final before = cubit.state.revision;
        cubit
          ..edit(TransferField.walletNumber, 'x')
          ..discard();
        expect(cubit.state.draft, sampleTransfer);
        expect(cubit.state.revision, before + 1);
      },
    );

    test('ADM-05: save sends trimmed values and counts the save', () async {
      await cubit.load();
      cubit.edit(TransferField.instapayIpa, '  new@instapay ');
      await cubit.save();
      expect(repo.transferSaves.single.instapay.ipa, 'new@instapay');
      expect(cubit.state.saved.instapay.ipa, 'new@instapay');
      expect(cubit.state.draft, cubit.state.saved);
      expect(cubit.state.savedCount, 1);
      expect(cubit.state.saving, isFalse);
      expect(cubit.state.isDirty, isFalse);
    });

    test(
      'ADM-05: save rebuilds the form only when trimming changed it',
      () async {
        await cubit.load();
        cubit.edit(TransferField.instapayIpa, 'clean@instapay');
        final before = cubit.state.revision;
        await cubit.save();
        expect(cubit.state.revision, before);
        cubit.edit(TransferField.instapayIpa, ' padded ');
        await cubit.save();
        expect(cubit.state.revision, before + 1);
      },
    );

    test('ADM-05: save shows saving and blocks edits meanwhile', () async {
      await cubit.load();
      cubit.edit(TransferField.walletNumber, 'x');
      repo.saveTransferGate = Completer();
      final pending = cubit.save();
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.saving, isTrue);
      cubit.edit(TransferField.walletNumber, 'y');
      expect(cubit.state.draft.wallet.number, 'x');
      await cubit.save();
      expect(repo.transferSaves, hasLength(1));
      repo.saveTransferGate!.complete(
        Success(cubit.state.draft.trimmed()),
      );
      await pending;
      expect(cubit.state.saving, isFalse);
    });

    test('ADM-05: save failure keeps the draft and shows the error', () async {
      await cubit.load();
      cubit.edit(TransferField.walletNumber, 'x');
      repo.saveTransferError = const AppError(ErrorCodes.invalidInput);
      await cubit.save();
      expect(cubit.state.saveError?.code, ErrorCodes.invalidInput);
      expect(cubit.state.draft.wallet.number, 'x');
      expect(cubit.state.saved, sampleTransfer);
      expect(cubit.state.savedCount, 0);
      expect(cubit.state.canSave, isTrue, reason: 'the teacher can retry');
    });

    test('ADM-05: editing clears a previous save error', () async {
      await cubit.load();
      cubit.edit(TransferField.walletNumber, 'x');
      repo.saveTransferError = const AppError(ErrorCodes.network);
      await cubit.save();
      cubit.edit(TransferField.walletNumber, 'xy');
      expect(cubit.state.saveError, isNull);
    });

    test('ADM-05: save with nothing changed does nothing', () async {
      await cubit.load();
      await cubit.save();
      expect(repo.transferSaves, isEmpty);
    });

    test('ADM-05: a reload keeps the save count', () async {
      await cubit.load();
      cubit.edit(TransferField.walletNumber, 'x');
      await cubit.save();
      await cubit.load();
      expect(cubit.state.savedCount, 1);
    });
  });
}
