@Tags(['golden'])
library;

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/home/domain/entities/home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_state.dart';
import 'package:sat_east_client/features/home/presentation/screens/home_screen.dart';
import 'package:sat_east_client/features/topic/domain/entities/current_step.dart';

import '../full_viewport_harness.dart';
import 'feature_golden_harness.dart';

class _HomeCubit extends MockCubit<HomeState> implements HomeCubit {}

const _topic = ContinueTopic(
  topicId: 'topic-id',
  slug: 'systems',
  title: 'Systems of linear equations',
  unitTitle: 'Algebra',
);

const _ready = HomeReady(
  firstName: 'Omar',
  courseTitle: 'SAT Math',
  unitTitle: 'Algebra',
  topic: _topic,
  topicSortLabel: '1.2',
  step: PracticeStep(6, 10),
  firstRun: false,
  passed: 9,
  total: 40,
  expiry: null,
  recent: HomeRecentStats(answers: 31, correct: 18, windowDays: 7),
  focus: HomeFocusSkill(
    name: 'Systems of equations',
    missed: 7,
    attempts: 12,
    topicId: 'systems-id',
  ),
  nextTopicTitle: 'Quadratics',
);

const _emptyWeek = HomeReady(
  firstName: 'Omar',
  courseTitle: 'SAT Math',
  unitTitle: 'Algebra',
  topic: _topic,
  topicSortLabel: '1.2',
  step: PracticeStep(6, 10),
  firstRun: false,
  passed: 9,
  total: 40,
  expiry: null,
  recent: HomeRecentStats(answers: 0, correct: 0, windowDays: 7),
);

Widget _home(HomeState state) {
  final cubit = _HomeCubit();
  whenListen(cubit, const Stream<HomeState>.empty(), initialState: state);
  when(cubit.retry).thenAnswer((_) async {});
  return Scaffold(
    body: BlocProvider<HomeCubit>.value(
      value: cubit,
      child: const HomeView(),
    ),
  );
}

void main() {
  for (final width in [360.0, 1280.0]) {
    for (final brightness in Brightness.values) {
      final name = 'home_${brightness.name}_${width.toInt()}';
      testWidgets('LRN-01: golden $name', (tester) async {
        await expectFeatureGolden(
          tester,
          name: name,
          width: width,
          height: width < 600 ? 900 : 800,
          brightness: brightness,
          location: '/',
          child: _home(const HomeLoaded(_ready)),
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('LRN-01: golden home_empty_week_light_360', (tester) async {
    await expectFeatureGolden(
      tester,
      name: 'home_empty_week_light_360',
      width: 360,
      height: 900,
      brightness: Brightness.light,
      location: '/',
      child: _home(const HomeLoaded(_emptyWeek)),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('LRN-01: golden home_light_360_text2x', (tester) async {
    await expectViewportGolden(
      tester,
      name: 'home_light_360_text2x',
      width: 360,
      height: 1600,
      textScale: 2,
      directory: '../baselines',
      child: _home(const HomeLoaded(_ready)),
    );
  });
}
