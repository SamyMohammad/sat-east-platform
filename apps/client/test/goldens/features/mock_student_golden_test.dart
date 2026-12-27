@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_entities.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_state.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_hub_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';
import 'package:sat_east_client/features/mock/presentation/mock_copy.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_exam_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_hub_screen.dart';
import 'package:sat_east_client/features/mock/presentation/screens/mock_pre_exam_screen.dart';
import 'package:sat_east_client/features/mock/presentation/widgets/mock_reference_sheet.dart';

import '../../features/mock/mock_fakes.dart';
import '../../features/mock/mock_report_fakes.dart';
import '../../features/mock/presentation/mock_exam_fixture.dart';
import 'feature_golden_harness.dart';

Future<MockHubCubit> _loaded(
  WidgetTester tester,
  FakeMockRepository repo,
) async {
  final cubit = MockHubCubit(repo);
  addTearDown(cubit.close);
  await tester.runAsync(cubit.load);
  return cubit;
}

void main() {
  for (final width in [360.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      final suffix = '${brightness.name}_${width.toInt()}';
      testWidgets('MCK-01: golden mock_hub_loaded_$suffix', (tester) async {
        final repo = FakeMockRepository()
          ..hubResult = const Success(MockHubFixtures.allStates);
        final cubit = await _loaded(tester, repo);
        await expectFeatureGolden(
          tester,
          name: 'mock_hub_loaded_$suffix',
          width: width,
          brightness: brightness,
          location: '/mock-exams',
          child: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: const MockHubView(),
            ),
          ),
        );
      });
    }

    testWidgets('MCK-01: golden mock_pre_exam_light_${width.toInt()}', (
      tester,
    ) async {
      final cubit = await _loaded(tester, FakeMockRepository());
      await expectFeatureGolden(
        tester,
        name: 'mock_pre_exam_light_${width.toInt()}',
        width: width,
        brightness: Brightness.light,
        location: '/mock-exams/start',
        child: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const MockPreExamView(),
          ),
        ),
      );
    });
  }

  _examGoldens();
}

const _result = MockResult(
  id: 'r1',
  route: 'M2H',
  rawM1: 18,
  rawM2: 15,
  estLow: 560,
  estHigh: 620,
  domains: [
    DomainScore(domain: 'Advanced Math', correct: 6, total: 13),
    DomainScore(domain: 'Algebra', correct: 9, total: 13),
    DomainScore(domain: 'Geometry and Trigonometry', correct: 4, total: 8),
    DomainScore(
      domain: 'Problem-Solving and Data Analysis',
      correct: 7,
      total: 10,
    ),
  ],
);

/// The exam screen in pinned states (a fake cubit: no ticker, no timers).
void _examGoldens() {
  final cases = <(String, MockExamState, List<(Brightness, double)>)>[
    (
      'mock_exam_module_mcq',
      fixtureModule(
        answers: const {'q1': 'B', 'q2': '3/4'},
        marked: const {'q1'},
      ).copyWith(
        eliminated: const {
          'q1': {'C'},
        },
      ),
      _all,
    ),
    (
      'mock_exam_module_spr',
      fixtureModule(index: 1, answers: const {'q2': '3/4'}),
      [(Brightness.light, 360), (Brightness.dark, 1280)],
    ),
    (
      'mock_exam_module_warning',
      fixtureModule(remaining: const Duration(minutes: 4, seconds: 30)),
      [(Brightness.light, 360), (Brightness.light, 1280)],
    ),
    (
      'mock_exam_review',
      fixtureModule(
        index: 1,
        answers: const {'q1': 'B', 'q2': '3/4'},
        marked: const {'q3'},
        reviewOpen: true,
      ),
      _all,
    ),
    (
      'mock_exam_gap',
      MockExamGap(
        groupId: fakeGroupId,
        gapUntil: fixtureServerNow,
        remaining: const Duration(minutes: 4, seconds: 5),
      ),
      [(Brightness.light, 360), (Brightness.dark, 1280)],
    ),
    (
      'mock_exam_finished_range',
      const MockExamFinished(resultId: 'r1', result: _result),
      _all,
    ),
    (
      'mock_exam_finished_no_range',
      MockExamFinished(
        resultId: 'r1',
        result: MockResult(
          id: 'r1',
          route: 'M2E',
          rawM1: _result.rawM1,
          rawM2: _result.rawM2,
          estLow: null,
          estHigh: null,
          domains: _result.domains,
        ),
      ),
      [(Brightness.light, 360), (Brightness.dark, 1280)],
    ),
  ];
  for (final (name, state, variants) in cases) {
    for (final (brightness, width) in variants) {
      final suffix = '${brightness.name}_${width.toInt()}';
      testWidgets('MCK-01: golden ${name}_$suffix', (tester) async {
        await expectFeatureGolden(
          tester,
          name: '${name}_$suffix',
          width: width,
          brightness: brightness,
          location: '/mock-exams/run/g',
          child: _examScreen(state),
        );
      });
    }
  }

  // The report below the score, scrolled to the first wrong card.
  for (final (brightness, width) in [
    (Brightness.light, 360.0),
    (Brightness.dark, 1280.0),
  ]) {
    final suffix = '${brightness.name}_${width.toInt()}';
    testWidgets('MCK-04: golden mock_report_questions_$suffix', (tester) async {
      await expectFeatureGolden(
        tester,
        name: 'mock_report_questions_$suffix',
        width: width,
        brightness: brightness,
        location: '/mock-exams/run/g',
        child: _examScreen(
          const MockExamFinished(resultId: 'r1', result: _result),
        ),
        interact: (tester) async {
          await tester.scrollUntilVisible(
            find.text(MockCopy.reportQuestion(1, 1)),
            300,
          );
        },
      );
    });
  }

  // The reference sheet: a bottom sheet at 360, a dialog at 1280.
  for (final (brightness, width) in [
    (Brightness.light, 360.0),
    (Brightness.light, 1280.0),
    (Brightness.dark, 1280.0),
  ]) {
    final suffix = '${brightness.name}_${width.toInt()}';
    testWidgets('MCK-01: golden mock_exam_reference_$suffix', (tester) async {
      await expectFeatureGolden(
        tester,
        name: 'mock_exam_reference_$suffix',
        width: width,
        brightness: brightness,
        location: '/mock-exams/run/g',
        child: _examScreen(fixtureModule(answers: const {'q1': 'B'})),
        interact: (tester) async {
          await tester.tap(find.byType(MockReferenceButton));
        },
      );
    });
  }
}

const List<(Brightness, double)> _all = [
  (Brightness.light, 360.0),
  (Brightness.light, 1280.0),
  (Brightness.dark, 360.0),
  (Brightness.dark, 1280.0),
];

Widget _examScreen(MockExamState state) => Scaffold(
  body: MultiBlocProvider(
    providers: [
      BlocProvider<MockExamCubit>.value(value: fakeExamCubit(state)),
      BlocProvider<MockReportCubit>.value(
        value: fakeReportCubit(MockReportLoaded(fakeMockReport())),
      ),
    ],
    child: const MockExamView(),
  ),
);
