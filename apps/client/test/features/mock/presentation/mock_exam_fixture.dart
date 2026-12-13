import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';

import '../mock_fakes.dart';

class FakeMockExamCubit extends MockCubit<MockExamState>
    implements MockExamCubit {}

final fixtureServerNow = DateTime.utc(2026, 12, 6, 10);

/// The three-question [fakeModule] in a running state.
MockExamModule fixtureModule({
  int index = 0,
  Map<String, String?> answers = const {},
  Set<String> marked = const {},
  Duration remaining = const Duration(minutes: 10),
  bool submitting = false,
  bool reviewOpen = false,
  AppError? submitError,
}) => MockExamModule(
  module: fakeModule(serverNow: fixtureServerNow),
  remaining: remaining,
  index: index,
  answers: answers,
  marked: marked,
  submitting: submitting,
  reviewOpen: reviewOpen,
  submitError: submitError,
);

FakeMockExamCubit fakeExamCubit(
  MockExamState state, {
  Stream<MockExamState>? stream,
}) {
  final cubit = FakeMockExamCubit();
  whenListen(
    cubit,
    stream ?? const Stream<MockExamState>.empty(),
    initialState: state,
  );
  when(cubit.start).thenAnswer((_) async {});
  when(cubit.submitModule).thenAnswer((_) async {});
  when(cubit.startModule2).thenAnswer((_) async {});
  when(cubit.close).thenAnswer((_) async {});
  return cubit;
}

/// Pumps [child] under [cubit] at [width] x 800.
Future<void> pumpExamWidget(
  WidgetTester tester,
  FakeMockExamCubit cubit,
  Widget child, {
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: BlocProvider<MockExamCubit>.value(value: cubit, child: child),
      ),
    ),
  );
  await tester.pump();
}

class FakeMockReportCubit extends MockCubit<MockReportState>
    implements MockReportCubit {}

/// A [MockReportCubit] fake in [state]; `load` and `close` are stubbed.
FakeMockReportCubit fakeReportCubit(
  MockReportState state, {
  Stream<MockReportState>? stream,
}) {
  final cubit = FakeMockReportCubit();
  whenListen(
    cubit,
    stream ?? const Stream<MockReportState>.empty(),
    initialState: state,
  );
  when(cubit.load).thenAnswer((_) async {});
  when(cubit.close).thenAnswer((_) async {});
  return cubit;
}
