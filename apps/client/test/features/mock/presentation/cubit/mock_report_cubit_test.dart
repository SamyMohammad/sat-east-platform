import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/domain/usecases/load_mock_report.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';

import '../../mock_fakes.dart';
import '../../mock_report_fakes.dart';

/// A [LoadMockReport] whose repositories are fakes; `gate` holds the load.
class _Harness {
  _Harness() {
    reviews
      ..results['attempt-1'] = Success(
        fakeReview(questions: [reviewQuestion('a1', correct: false)]),
      )
      ..results['attempt-2'] = Success(
        fakeReview(questions: [reviewQuestion('b1', correct: true)]),
      );
    cubit = MockReportCubit(LoadMockReport(mock, reviews), fakeGroupId);
  }

  final mock = FakeMockRepository();
  final reviews = FakeAttemptReviewRepository();
  late final MockReportCubit cubit;
}

Future<void> _settle() async {
  for (var i = 0; i < 8; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('MCK-04: starts loading', () {
    final h = _Harness();
    expect(h.cubit.state, const MockReportLoading());
    unawaited(h.cubit.close());
  });

  test('MCK-04: load emits loading then the report', () async {
    final h = _Harness();
    final states = <MockReportState>[];
    final sub = h.cubit.stream.listen(states.add);
    await h.cubit.load();
    await _settle();
    expect(states.first, const MockReportLoading());
    final loaded = h.cubit.state as MockReportLoaded;
    expect(loaded.report.missed.single.question.id, 'a1');
    expect(h.mock.moduleAttemptsCalls, [fakeGroupId]);
    await sub.cancel();
    await h.cubit.close();
  });

  test('MCK-04: a failed load emits the error', () async {
    final h = _Harness();
    h.mock.moduleAttemptsResult = const Failure(AppError(ErrorCodes.network));
    await h.cubit.load();
    expect((h.cubit.state as MockReportFailed).error.code, ErrorCodes.network);
    await h.cubit.close();
  });

  test('MCK-04: retry after a failure loads again', () async {
    final h = _Harness();
    h.mock.moduleAttemptsResult = const Failure(AppError(ErrorCodes.network));
    await h.cubit.load();
    expect(h.cubit.state, isA<MockReportFailed>());
    h.mock.moduleAttemptsResult = FakeMockRepository().moduleAttemptsResult;
    await h.cubit.load();
    expect(h.cubit.state, isA<MockReportLoaded>());
    expect(h.mock.moduleAttemptsCalls, hasLength(2));
    await h.cubit.close();
  });

  test('MCK-04: no emit after close', () async {
    final h = _Harness();
    final future = h.cubit.load();
    await h.cubit.close();
    await expectLater(future, completes);
    expect(h.cubit.isClosed, isTrue);
  });

  test('MCK-04: a stale load is dropped', () async {
    final h = _Harness();
    // First load fails slowly, second load succeeds at once.
    final gate = Completer<void>();
    final slow = _GatedMock(gate.future)
      ..moduleAttemptsResult = const Failure(AppError(ErrorCodes.network));
    final cubit = MockReportCubit(LoadMockReport(slow, h.reviews), fakeGroupId);
    final first = cubit.load();
    slow
      ..gated = false
      ..moduleAttemptsResult = FakeMockRepository().moduleAttemptsResult;
    final second = cubit.load();
    await second;
    expect(cubit.state, isA<MockReportLoaded>());
    gate.complete();
    await first;
    expect(cubit.state, isA<MockReportLoaded>());
    await cubit.close();
    await h.cubit.close();
  });
}

class _GatedMock extends FakeMockRepository {
  _GatedMock(this._gate);
  final Future<void> _gate;
  bool gated = true;
  @override
  Future<Result<List<MockModuleAttempt>>> moduleAttempts(String groupId) async {
    final wait = gated;
    final result = await super.moduleAttempts(groupId);
    if (wait) await _gate;
    return result;
  }
}
