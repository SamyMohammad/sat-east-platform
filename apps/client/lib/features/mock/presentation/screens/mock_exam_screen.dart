import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/router/app_router.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_finished_view.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_gap_view.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_module_view.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_notices.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_page_column.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_reference_sheet.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_review_page.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/error_retry.dart';
import 'package:sat_east_client/shared/widgets/timed_leave_guard.dart';

/// One mock run, full screen outside the student shell. Opens cold (reload,
/// deep link, Resume): the cubit asks the server where the run stands.
class MockExamScreen extends StatelessWidget {
  const MockExamScreen({required this.groupId, this.onConfirmLeave, super.key});

  final String groupId;

  /// Receives the leave check the route's `onExit` calls.
  final LeaveSink? onConfirmLeave;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    key: ValueKey(groupId),
    providers: [
      BlocProvider<MockExamCubit>(
        create: (_) {
          final cubit = getIt<MockExamCubit>(param1: groupId);
          unawaited(cubit.start());
          return cubit;
        },
      ),
      // Lazy: created by the first widget that reads it, which is the report
      // below the score. Nothing loads before the mock is finished.
      BlocProvider<MockReportCubit>(
        create: (_) {
          final cubit = getIt<MockReportCubit>(param1: groupId);
          unawaited(cubit.load());
          return cubit;
        },
      ),
    ],
    child: Scaffold(
      body: _LeaveGuard(
        onConfirmLeave: onConfirmLeave,
        child: const MockExamView(),
      ),
    ),
  );
}

/// The leave question for a running module (not while it is submitted or out
/// of time; every other stage leaves freely).
class _LeaveGuard extends StatelessWidget {
  const _LeaveGuard({required this.onConfirmLeave, required this.child});

  final LeaveSink? onConfirmLeave;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MockExamCubit>();
    return TimedLeaveGuard(
      title: MockCopy.leaveTitle,
      isActive: () {
        final state = cubit.state;
        return state is MockExamModule &&
            !state.submitting &&
            state.remaining > Duration.zero;
      },
      isSaved: () {
        final state = cubit.state;
        return state is! MockExamModule || !state.unsaved;
      },
      changes: cubit.stream,
      onConfirmLeave: onConfirmLeave,
      exitGuard: getIt.isRegistered<ExitGuard>() ? getIt<ExitGuard>() : null,
      child: child,
    );
  }
}

/// Reads [MockExamCubit] from context and renders its stage.
class MockExamView extends StatelessWidget {
  const MockExamView({super.key});

  static bool _rebuild(MockExamState previous, MockExamState next) =>
      previous.runtimeType != next.runtimeType ||
      next is MockExamFailed ||
      (previous is MockExamModule &&
          next is MockExamModule &&
          previous.reviewOpen != next.reviewOpen);

  @override
  Widget build(BuildContext context) => SafeArea(
    child: BlocBuilder<MockExamCubit, MockExamState>(
      buildWhen: _rebuild,
      builder: (context, state) => switch (state) {
        MockExamLoading() => const MockPageColumn(children: [AppSkeleton()]),
        MockExamFailed(:final error) => ErrorRetry(
          title: MockCopy.errorTitle(error.code),
          message: MockCopy.errorBody(error.code),
          onRetry: () => unawaited(context.read<MockExamCubit>().start()),
          secondaryLabel: MockCopy.backToHub,
          onSecondary: () => context.go(AppRoutes.mockExams),
        ),
        MockExamModule(:final reviewOpen) => MockReferenceHost(
          child: Column(
            children: [
              const MockNotices(),
              Expanded(
                child: reviewOpen
                    ? const MockReviewPage()
                    : const MockModuleView(),
              ),
            ],
          ),
        ),
        MockExamGap() => const MockGapView(),
        MockExamFinished() => const MockFinishedView(),
      },
    ),
  );
}
