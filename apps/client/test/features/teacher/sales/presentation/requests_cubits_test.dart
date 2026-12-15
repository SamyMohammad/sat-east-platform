import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/payments/domain/entities/order_status.dart';
import 'package:sat_east_client/features/payments/domain/entities/payment_email_event.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/payment_requests_page.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_state.dart';

import '../sales_fixtures.dart';

void main() {
  late FakeSalesRepository repo;
  setUp(() => repo = FakeSalesRepository());

  group('PaymentRequestsCubit', () {
    late PaymentRequestsCubit cubit;
    setUp(() {
      cubit = PaymentRequestsCubit(repo);
      repo.pages['under_review'] = {
        1: pageOf([request(id: 'a'), request(id: 'b')], total: 30),
        2: pageOf([request(id: 'c')], page: 2, total: 30),
      };
      repo.pages['approved'] = {
        1: pageOf([request(id: 'x', status: 'approved')]),
      };
    });
    tearDown(() => cubit.close());

    test('PAY-03: starts loading with the under_review filter', () {
      expect(cubit.state.phase, RequestsPhase.loading);
      expect(cubit.state.status, OrderStatus.underReview);
    });

    test('PAY-03: load asks for under_review page 1 by default', () async {
      await cubit.load();
      expect(repo.listCalls.single, (status: OrderStatus.underReview, page: 1));
      expect(cubit.state.phase, RequestsPhase.loaded);
      expect(cubit.state.data?.rows.map((r) => r.orderId), ['a', 'b']);
    });

    test('PAY-03: load failure emits the error', () async {
      repo.listError = const AppError(ErrorCodes.network);
      await cubit.load();
      expect(cubit.state.phase, RequestsPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
    });

    test('PAY-03: retry reloads after an error', () async {
      repo.listError = const AppError(ErrorCodes.network);
      await cubit.load();
      repo.listError = null;
      await cubit.retry();
      expect(cubit.state.phase, RequestsPhase.loaded);
    });

    test('PAY-03: load keeps a selection that is on the page', () async {
      await cubit.load(selectedId: 'b');
      expect(cubit.state.selectedId, 'b');
      expect(cubit.state.selected?.orderId, 'b');
    });

    test('PAY-03: load drops a selection that is not on the page', () async {
      await cubit.load(selectedId: 'nope');
      expect(cubit.state.selectedId, isNull);
    });

    test('PAY-03: setStatus loads page 1 and clears the selection', () async {
      await cubit.load(selectedId: 'a');
      await cubit.setStatus(OrderStatus.approved);
      expect(repo.listCalls.last, (status: OrderStatus.approved, page: 1));
      expect(cubit.state.status, OrderStatus.approved);
      expect(cubit.state.selectedId, isNull);
    });

    test('PAY-03: setStatus(null) lists every status', () async {
      await cubit.load();
      await cubit.setStatus(null);
      expect(repo.listCalls.last, (status: null, page: 1));
      expect(cubit.state.status, isNull);
    });

    test('PAY-03: setting the same status does nothing', () async {
      await cubit.load();
      await cubit.setStatus(OrderStatus.underReview);
      expect(repo.listCalls, hasLength(1));
    });

    test('PAY-03: nextPage and previousPage move between pages', () async {
      await cubit.load();
      await cubit.nextPage();
      expect(cubit.state.page, 2);
      expect(cubit.state.data?.rows.single.orderId, 'c');
      await cubit.nextPage();
      expect(repo.listCalls, hasLength(2), reason: 'no page after the last');
      await cubit.previousPage();
      expect(cubit.state.page, 1);
      await cubit.previousPage();
      expect(repo.listCalls, hasLength(3), reason: 'no page before the first');
    });

    test('PAY-03: select changes only the selection', () async {
      await cubit.load();
      cubit.select('a');
      expect(cubit.state.selectedId, 'a');
      expect(cubit.state.phase, RequestsPhase.loaded);
      cubit.select(null);
      expect(cubit.state.selectedId, isNull);
    });

    test('PAY-03: refresh keeps the selection and skips loading', () async {
      await cubit.load(selectedId: 'a');
      repo.pages['under_review'] = {
        1: pageOf([request(id: 'a'), request(id: 'd')]),
      };
      final phases = <RequestsPhase>[];
      final sub = cubit.stream.listen((s) => phases.add(s.phase));
      await cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(phases, [RequestsPhase.loaded]);
      expect(cubit.state.selectedId, 'a');
      expect(cubit.state.data?.rows, hasLength(2));
    });

    test('PAY-03: refresh clears a selection that disappeared', () async {
      await cubit.load(selectedId: 'a');
      repo.pages['under_review'] = {
        1: pageOf([request(id: 'b')]),
      };
      await cubit.refresh();
      expect(cubit.state.selectedId, isNull);
      expect(cubit.state.data?.rows.single.orderId, 'b');
    });

    test('PAY-03: refresh failure emits the error', () async {
      await cubit.load();
      repo.listError = const AppError(ErrorCodes.internal);
      await cubit.refresh();
      expect(cubit.state.phase, RequestsPhase.error);
    });

    test('PAY-03: a stale response does not overwrite a newer one', () async {
      final gate = Completer<Result<PaymentRequestsPage>>();
      repo.listGate = gate;
      final first = cubit.load();
      repo.listGate = null;
      await cubit.setStatus(OrderStatus.approved);
      gate.complete(Success(pageOf([request(id: 'stale')])));
      await first;
      expect(cubit.state.status, OrderStatus.approved);
      expect(cubit.state.data?.rows.single.orderId, 'x');
    });

    test('PAY-03: a result arriving after close emits nothing', () async {
      repo.listGate = Completer();
      final load = cubit.load();
      await cubit.close();
      repo.listGate!.complete(Success(pageOf(const [])));
      await load;
      expect(cubit.isClosed, isTrue);
    });
  });

  group('RequestDecisionCubit', () {
    late RequestDecisionCubit cubit;
    setUp(() => cubit = RequestDecisionCubit(repo));
    tearDown(() => cubit.close());

    test('PAY-03: approve emits submitting then succeeded', () async {
      final emitted = expectLater(
        cubit.stream,
        emitsInOrder([
          const RequestDecisionSubmitting(RequestDecision.approve),
          const RequestDecisionSucceeded(RequestDecision.approve),
        ]),
      );
      await cubit.approve('o1');
      await emitted;
      expect(repo.approved, ['o1']);
      expect(cubit.state.needsRefresh, isTrue);
    });

    test('PAY-03: reject sends the trimmed reason', () async {
      await cubit.reject('o1', '  Wrong amount \n');
      expect(repo.rejected, [('o1', 'Wrong amount')]);
      expect(
        cubit.state,
        const RequestDecisionSucceeded(RequestDecision.reject),
      );
    });

    for (final reason in ['', '   ', 'x' * 501]) {
      test('PAY-03: reject ignores a bad reason (${reason.length})', () async {
        await cubit.reject('o1', reason);
        expect(repo.rejected, isEmpty);
        expect(cubit.state, const RequestDecisionIdle());
      });
    }

    test('PAY-12: approve notifies once with the approved event', () async {
      await cubit.approve('o1');
      expect(repo.notified, [('o1', PaymentEmailEvent.approved)]);
    });

    test('PAY-12: reject notifies once with the rejected event', () async {
      await cubit.reject('o1', 'Wrong amount');
      expect(repo.notified, [('o1', PaymentEmailEvent.rejected)]);
    });

    test('PAY-12: a failed decision sends no email', () async {
      repo.decisionResult = const Failure(AppError(ErrorCodes.network));
      await cubit.approve('o1');
      await cubit.reject('o1', 'why');
      expect(repo.notified, isEmpty);
    });

    test('PAY-12: a failed email does not change the outcome', () async {
      repo.notifyResult = const Failure(AppError(ErrorCodes.internal));
      await cubit.approve('o1');
      expect(
        cubit.state,
        const RequestDecisionSucceeded(RequestDecision.approve),
      );
    });

    test('PAY-03: a 500-character reason is accepted', () async {
      await cubit.reject('o1', 'x' * 500);
      expect(repo.rejected, hasLength(1));
    });

    test('PAY-03: invalid_state fails and asks for a refresh', () async {
      repo.decisionResult = const Failure(AppError(ErrorCodes.invalidState));
      await cubit.approve('o1');
      final state = cubit.state as RequestDecisionFailed;
      expect(state.alreadyDecided, isTrue);
      expect(state.needsRefresh, isTrue);
    });

    for (final code in [
      ErrorCodes.forbidden,
      ErrorCodes.alreadyEnrolled,
      ErrorCodes.invalidInput,
      ErrorCodes.network,
    ]) {
      test('PAY-03: $code fails without a refresh', () async {
        repo.decisionResult = Failure(AppError(code));
        await cubit.reject('o1', 'why');
        final state = cubit.state as RequestDecisionFailed;
        expect(state.error.code, code);
        expect(state.decision, RequestDecision.reject);
        expect(state.needsRefresh, isFalse);
      });
    }

    test('PAY-11: refund emits submitting then succeeded', () async {
      final emitted = expectLater(
        cubit.stream,
        emitsInOrder([
          const RequestDecisionSubmitting(RequestDecision.refund),
          const RequestDecisionSucceeded(RequestDecision.refund),
        ]),
      );
      await cubit.refund('o1');
      await emitted;
      expect(repo.refunded, ['o1']);
      expect(cubit.state.needsRefresh, isTrue);
    });

    test('PAY-12: a refund sends no email', () async {
      await cubit.refund('o1');
      expect(repo.refunded, ['o1']);
      expect(repo.notified, isEmpty);
    });

    test('PAY-11: refund_window_closed fails without a refresh', () async {
      repo.decisionResult = const Failure(
        AppError(ErrorCodes.refundWindowClosed),
      );
      await cubit.refund('o1');
      final state = cubit.state as RequestDecisionFailed;
      expect(state.decision, RequestDecision.refund);
      expect(state.error.code, ErrorCodes.refundWindowClosed);
      expect(state.needsRefresh, isFalse);
    });

    test('PAY-11: invalid_state on refund asks for a refresh', () async {
      repo.decisionResult = const Failure(AppError(ErrorCodes.invalidState));
      await cubit.refund('o1');
      expect(cubit.state.needsRefresh, isTrue);
    });

    test('PAY-11: a refund while another decision runs is ignored', () async {
      final gate = Completer<Result<void>>();
      final slow = _GatedRepo(gate);
      final gated = RequestDecisionCubit(slow);
      final first = gated.approve('o1');
      await gated.refund('o1');
      expect(slow.refunded, isEmpty);
      gate.complete(const Success(null));
      await first;
      await gated.close();
    });

    test('PAY-03: a second decision while submitting is ignored', () async {
      final gate = Completer<Result<void>>();
      final slow = _GatedRepo(gate);
      final gated = RequestDecisionCubit(slow);
      final first = gated.approve('o1');
      await gated.approve('o1');
      expect(slow.calls, 1);
      gate.complete(const Success(null));
      await first;
      await gated.close();
    });

    test('PAY-03: a result arriving after close emits nothing', () async {
      final gate = Completer<Result<void>>();
      final gated = RequestDecisionCubit(_GatedRepo(gate));
      final run = gated.approve('o1');
      await gated.close();
      gate.complete(const Success(null));
      await run;
      expect(gated.isClosed, isTrue);
    });
  });

  group('ProofImageCubit', () {
    late ProofImageCubit cubit;
    setUp(() => cubit = ProofImageCubit(repo));
    tearDown(() => cubit.close());

    test('PAY-03: load emits loading then the bytes', () async {
      repo.proofResult = Success(tinyPng);
      final emitted = expectLater(
        cubit.stream,
        emitsInOrder([const ProofImageLoading(), ProofImageLoaded(tinyPng)]),
      );
      await cubit.load('u/o1/p.png');
      await emitted;
      expect(repo.proofCalls, ['u/o1/p.png']);
    });

    test('PAY-03: proof_not_found becomes missing, not an error', () async {
      repo.proofResult = const Failure(AppError(ErrorCodes.proofNotFound));
      await cubit.load('p');
      expect(cubit.state, const ProofImageMissing());
    });

    test('PAY-03: other failures become an error, retry reloads', () async {
      repo.proofResult = const Failure(AppError(ErrorCodes.network));
      await cubit.load('p');
      expect(cubit.state, const ProofImageError(AppError(ErrorCodes.network)));
      repo.proofResult = Success(tinyPng);
      await cubit.retry();
      expect(cubit.state, ProofImageLoaded(tinyPng));
      expect(repo.proofCalls, ['p', 'p']);
    });

    test('PAY-03: retry before any load does nothing', () async {
      await cubit.retry();
      expect(repo.proofCalls, isEmpty);
    });

    test('PAY-03: closing during a download emits nothing', () async {
      await cubit.close();
      await cubit.load('p');
      expect(repo.proofCalls, isEmpty);
    });
  });
}

class _GatedRepo extends FakeSalesRepository {
  _GatedRepo(this.gate);

  final Completer<Result<void>> gate;
  int calls = 0;

  @override
  Future<Result<void>> approve(String orderId) {
    calls++;
    return gate.future;
  }
}
