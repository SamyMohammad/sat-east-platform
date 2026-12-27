import 'package:bloc_test/bloc_test.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/course_map/domain/entities/course_map.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';
import 'package:sat_east_client/features/skills/domain/repositories/skills_repository.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_cubit.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_state.dart';
import 'package:sat_east_client/features/skills/presentation/screens/skills_screen.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_band_chip.dart';
import 'package:sat_east_client/features/skills/presentation/widgets/mastery_trend_chart.dart';
import 'package:sat_east_client/shared/widgets/app_skeleton.dart';
import 'package:sat_east_client/shared/widgets/growing_bar.dart';

import '../skills_fixtures.dart';

class FakeSkillsCubit extends MockCubit<SkillsState> implements SkillsCubit {}

class _SkillsRepository extends Mock implements SkillsRepository {}

class _CourseMapRepository extends Mock implements CourseMapRepository {}

/// A real cubit whose course map has the skills fixture's topic t2 locked.
Future<SkillsCubit> _lockedTopicCubit() async {
  final skills = _SkillsRepository();
  final courseMap = _CourseMapRepository();
  when(
    () => skills.load('c1'),
  ).thenAnswer((_) async => Success(skillsOverviewFixture));
  when(courseMap.getCourseMap).thenAnswer(
    (_) async => const Success(
      CourseMap(
        courseId: 'c1',
        slug: 'sat-math',
        title: 'SAT Math',
        continueTopic: null,
        units: [
          MapUnit(
            title: null,
            topics: [
              MapTopic(
                id: 't2',
                slug: 'systems',
                title: 'Systems',
                sortLabel: '2',
                isFreePreview: false,
                status: TopicStatus.locked,
                lockReason: PreviousQuiz('Linear equations'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  final cubit = SkillsCubit(skills, courseMap);
  await cubit.load();
  return cubit;
}

SkillsOverview _overview({
  List<SkillMastery>? skills,
  List<TrendPoint>? trend,
  SkillsSummary? summary,
  List<WeakSkill>? weak,
}) => SkillsOverview(
  summary: summary ?? skillsOverviewFixture.summary,
  skills: skills ?? skillsOverviewFixture.skills,
  weak: weak ?? skillsOverviewFixture.weak,
  trend: trend ?? skillsOverviewFixture.trend,
  topics: skillsOverviewFixture.topics,
);

Future<FakeSkillsCubit> _pump(
  WidgetTester tester,
  SkillsState state, {
  double width = 360,
  double height = 3000,
  bool reduced = false,
  double textScale = 1,
  bool accessApp = false,
  SkillsCubit? real,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cubit = FakeSkillsCubit();
  whenListen(cubit, const Stream<SkillsState>.empty(), initialState: state);
  when(cubit.retry).thenAnswer((_) async {});
  final router = GoRouter(
    initialLocation: '/skills',
    routes: [
      GoRoute(
        path: '/skills',
        builder: (_, _) => Scaffold(
          body: BlocProvider<SkillsCubit>.value(
            value: real ?? cubit,
            child: SkillsView(accessApp: accessApp),
          ),
        ),
      ),
      GoRoute(
        path: '/courses',
        builder: (_, _) => const Scaffold(body: Text('courses page')),
        routes: [
          GoRoute(
            path: 'topics/:id/practice',
            builder: (_, s) =>
                Scaffold(body: Text('practice:${s.pathParameters['id']}')),
          ),
          GoRoute(
            path: 'topics/:id',
            builder: (_, s) =>
                Scaffold(body: Text('topic:${s.pathParameters['id']}')),
          ),
        ],
      ),
      GoRoute(
        path: '/activate',
        builder: (_, _) => const Scaffold(body: Text('activation form')),
      ),
      GoRoute(
        path: '/catalogue',
        builder: (_, _) => const Scaffold(body: Text('catalogue page')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    MaterialApp.router(
      theme: AppTheme.light(),
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduced,
          textScaler: TextScaler.linear(textScale),
        ),
        child: child!,
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return cubit;
}

Finder _in(Finder parent, Finder child) =>
    find.descendant(of: parent, matching: child);

void main() {
  group('ANL-01: SkillsView', () {
    testWidgets('ANL-01: loading shows the skeleton', (tester) async {
      await _pump(tester, const SkillsLoading());

      expect(find.byType(AppSkeleton), findsNWidgets(5));
      expect(find.text('Where your points go'), findsOneWidget);
    });

    testWidgets('ANL-01: head_has_title_answers_and_solved', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.text('Where your points go'), findsOneWidget);
      expect(
        find.text(
          'From your 31 graded answers across practice, homework and '
          'quizzes.',
        ),
        findsOneWidget,
      );
      expect(find.text('12 of 40 questions solved'), findsOneWidget);
    });

    testWidgets('ANL-01: head_subtitle_singular', (tester) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            summary: const SkillsSummary(
              solved: 0,
              total: 40,
              gradedAnswers: 1,
            ),
          ),
          'c1',
        ),
      );

      expect(
        find.text(
          'From your 1 graded answer across practice, homework and quizzes.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('ANL-01: costly_block_names_the_skill_with_most_misses', (
      tester,
    ) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      final costly = find.byKey(const ValueKey('skills-costly'));
      expect(_in(costly, find.text('Systems of equations')), findsOneWidget);
      expect(
        _in(
          costly,
          find.text(
            'Costs you the most: 4 missed of 7 answers.',
            findRichText: true,
          ),
        ),
        findsOneWidget,
      );
    });

    testWidgets('ANL-01: costly_block_practise_opens_the_topic', (
      tester,
    ) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      final practise = find.text('Practise this skill');
      await tester.ensureVisible(practise);
      await tester.tap(practise);
      await tester.pumpAndSettle();

      expect(find.text('topic:t2'), findsOneWidget);
    });

    testWidgets('ANL-01: costly_block_without_topic_hides_the_button', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(_overview(weak: const []), 'c1'),
      );

      expect(find.byKey(const ValueKey('skills-costly')), findsOneWidget);
      expect(find.text('Practise this skill'), findsNothing);
    });

    testWidgets('ANL-01: costly_block_hidden_without_misses', (tester) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            skills: const [
              SkillMastery(
                code: 'A',
                name: 'Ratios',
                domain: 'Algebra',
                mastery: 90,
                attempts: 6,
                correct: 6,
                band: MasteryBand.strong,
              ),
            ],
          ),
          'c1',
        ),
      );

      expect(find.byKey(const ValueKey('skills-costly')), findsNothing);
      expect(find.text('Practise this skill'), findsNothing);
      expect(find.text('Missed answers by skill'), findsNothing);
    });

    testWidgets('ANL-01: costly_block_hidden_when_only_unrated_skills_miss', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            skills: const [
              SkillMastery(
                code: 'GEO.CIR',
                name: 'Circles',
                domain: 'Geometry',
                // The server sends a mastery for thin skills too.
                mastery: 33,
                attempts: 3,
                correct: 1,
                band: MasteryBand.thin,
              ),
              SkillMastery(
                code: 'ALG.LIN',
                name: 'Linear equations',
                domain: 'Algebra',
                mastery: 90,
                attempts: 6,
                correct: 6,
                band: MasteryBand.strong,
              ),
            ],
          ),
          'c1',
        ),
      );

      expect(find.byKey(const ValueKey('skills-costly')), findsNothing);
      expect(find.text('Missed answers by skill'), findsOneWidget);
      expect(find.byKey(const ValueKey('missed-GEO.CIR')), findsOneWidget);
    });

    testWidgets('ANL-01: costly_and_missed_hidden_when_no_correct_is_known', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            skills: const [
              SkillMastery(
                code: 'ALG.SYS',
                name: 'Systems of equations',
                domain: 'Algebra',
                mastery: 41,
                attempts: 7,
                band: MasteryBand.weak,
              ),
              SkillMastery(
                code: 'ALG.LIN',
                name: 'Linear equations',
                domain: 'Algebra',
                mastery: 82,
                attempts: 9,
                band: MasteryBand.strong,
              ),
            ],
          ),
          'c1',
        ),
      );

      expect(find.byKey(const ValueKey('skills-costly')), findsNothing);
      expect(find.text('Missed answers by skill'), findsNothing);
      expect(find.byKey(const ValueKey('ALG.SYS')), findsOneWidget);
    });

    testWidgets('ANL-01: costly_without_topic_offers_the_weakest_skill', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            skills: const [
              SkillMastery(
                code: 'ALG.LIN',
                name: 'Linear equations',
                domain: 'Algebra',
                mastery: 70,
                attempts: 12,
                correct: 5,
                band: MasteryBand.building,
              ),
              SkillMastery(
                code: 'ALG.SYS',
                name: 'Systems of equations',
                domain: 'Algebra',
                mastery: 41,
                attempts: 4,
                correct: 2,
                band: MasteryBand.weak,
              ),
            ],
          ),
          'c1',
        ),
      );

      final costly = find.byKey(const ValueKey('skills-costly'));
      expect(_in(costly, find.text('Linear equations')), findsOneWidget);
      expect(find.text('Practise this skill'), findsNothing);
      final weakest = _in(costly, find.text('Practise Systems of equations'));
      expect(weakest, findsOneWidget);

      await tester.ensureVisible(weakest);
      await tester.tap(weakest);
      await tester.pumpAndSettle();

      expect(find.text('topic:t2'), findsOneWidget);
    });

    testWidgets('ANL-01: practise opens practice when progress confirms it', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(skillsOverviewFixture, 'c1', practiceOpen: const {'t2'}),
      );
      await tester.tap(find.text('Practise this skill'));
      await tester.pumpAndSettle();
      expect(find.text('practice:t2'), findsOneWidget);
    });

    WeakSkill weakSkill(String code, String name, String topicId) => WeakSkill(
      code: code,
      name: name,
      mastery: 40,
      topicId: topicId,
      topicTitle: 'Topic $topicId',
    );

    testWidgets('ANL-01: a locked topic hides the practise actions', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          skillsOverviewFixture,
          'c1',
          lockedTopics: const {'t2'},
        ),
      );

      final costly = find.byKey(const ValueKey('skills-costly'));
      expect(
        _in(costly, find.textContaining('Costs you the most')),
        findsOneWidget,
      );
      expect(find.text('Practise this skill'), findsNothing);
      expect(
        find.byKey(const ValueKey('skills-costly-weakest')),
        findsNothing,
      );
    });

    testWidgets('ANL-01: practise picks the open topic of a skill', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            weak: [
              weakSkill('ALG.SYS', 'Systems of equations', 't2'),
              weakSkill('ALG.SYS', 'Systems of equations', 't3'),
            ],
          ),
          'c1',
          lockedTopics: const {'t2'},
        ),
      );

      await tester.tap(find.text('Practise this skill'));
      await tester.pumpAndSettle();
      expect(find.text('topic:t3'), findsOneWidget);
    });

    testWidgets('ANL-01: the weakest link skips a locked topic', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            weak: [
              weakSkill('ALG.SYS', 'Systems of equations', 't2'),
              weakSkill('ALG.LIN', 'Linear equations', 't1'),
            ],
          ),
          'c1',
          lockedTopics: const {'t2'},
        ),
      );

      final weakest = find.text('Practise Linear equations');
      await tester.ensureVisible(weakest);
      await tester.tap(weakest);
      await tester.pumpAndSettle();
      expect(find.text('topic:t1'), findsOneWidget);
    });

    testWidgets('ANL-01: focus next does not open a locked topic', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          SkillsOverview(
            summary: skillsOverviewFixture.summary,
            skills: skillsOverviewFixture.skills,
            weak: skillsOverviewFixture.weak,
            trend: skillsOverviewFixture.trend,
            topics: skillsOverviewFixture.topics,
            domains: const [
              DomainMastery(
                domain: 'Algebra',
                mean: 41,
                band: MasteryBand.weak,
                practised: 2,
                total: 2,
              ),
              DomainMastery(
                domain: 'Geometry',
                mean: 90,
                band: MasteryBand.strong,
                practised: 1,
                total: 1,
              ),
            ],
          ),
          'c1',
          lockedTopics: const {'t2'},
        ),
      );

      final focus = find.text('Focus next: Algebra');
      await tester.ensureVisible(focus);
      await tester.tap(focus);
      await tester.pumpAndSettle();
      expect(find.text('topic:t2'), findsNothing);
      expect(find.text('practice:t2'), findsNothing);
      expect(find.text('All skills'), findsOneWidget);
    });

    testWidgets('ANL-01: costly_with_topic_has_no_weakest_link', (
      tester,
    ) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.text('Practise this skill'), findsOneWidget);
      expect(find.textContaining('Practise Systems'), findsNothing);
    });

    testWidgets('ANL-01: missed_rows_sorted_with_count_and_status', (
      tester,
    ) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.text('Missed answers by skill'), findsOneWidget);
      final rows = [
        for (final code in ['ALG.SYS', 'ALG.LIN', 'GEO.CIR'])
          find.byKey(ValueKey('missed-$code')),
      ];
      for (final row in rows) {
        expect(row, findsOneWidget);
      }
      expect(
        tester.getTopLeft(rows[0]).dy,
        lessThan(tester.getTopLeft(rows[1]).dy),
      );
      expect(
        tester.getTopLeft(rows[1]).dy,
        lessThan(tester.getTopLeft(rows[2]).dy),
      );
      expect(_in(rows[0], find.text('4 of 7')), findsOneWidget);
      expect(_in(rows[0], find.text('Weak')), findsOneWidget);
      expect(_in(rows[0], find.byIcon(AppIcons.masteryWeak)), findsOneWidget);
      expect(_in(rows[1], find.text('1 of 9')), findsOneWidget);
      expect(_in(rows[1], find.text('Strong')), findsOneWidget);
    });

    testWidgets('ANL-01: missed_row_announces_count_and_band', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(
        find.bySemanticsLabel(
          'Systems of equations, 4 missed of 7 answers, Weak',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('ANL-01: band_shows_icon_and_word', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      for (final (band, word, icon) in [
        (MasteryBand.weak, 'Weak', AppIcons.masteryWeak),
        (MasteryBand.strong, 'Strong', AppIcons.masteryStrong),
        (MasteryBand.thin, 'Not enough answers yet', AppIcons.masteryThin),
      ]) {
        final status = find.byWidgetPredicate(
          (widget) => widget is MasteryBandStatus && widget.band == band,
        );
        expect(status, findsWidgets, reason: word);
        expect(_in(status.first, find.text(word)), findsOneWidget);
        expect(_in(status.first, find.byIcon(icon)), findsOneWidget);
      }
    });

    testWidgets('ANL-01: bands_use_their_semantic_colours', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));
      for (final band in MasteryBand.values) {
        final colors = tester.element(find.byType(SkillsView)).appColors;
        expect(band.color(colors), switch (band) {
          MasteryBand.weak => colors.incorrect,
          MasteryBand.building => colors.warning,
          MasteryBand.strong => colors.correct,
          MasteryBand.thin => colors.inkTertiary,
        });
      }
    });

    testWidgets('ANL-01: mastery_row_announces_name_value_and_band', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));
      expect(
        find.bySemanticsLabel(
          'Linear equations, 83 of 100, Strong, 82% correct · 1m 12s avg, '
          'up 12 points since Oct 12',
        ),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('ANL-01: building_band_shows_icon_and_word', (tester) async {
      final overview = _overview(
        skills: const [
          SkillMastery(
            code: 'B',
            name: 'Ratios',
            domain: 'Algebra',
            mastery: 60,
            attempts: 8,
            correct: 8,
            band: MasteryBand.building,
          ),
        ],
      );
      await _pump(tester, SkillsLoaded(overview, 'c1'));

      expect(find.text('Building'), findsOneWidget);
      expect(find.byIcon(AppIcons.masteryBuilding), findsOneWidget);
    });

    testWidgets('ANL-01: skills_grouped_by_domain', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.text('Algebra'), findsWidgets);
      expect(find.text('Geometry'), findsOneWidget);
      final lin = find.byKey(const ValueKey('ALG.LIN'));
      expect(_in(lin, find.text('Linear equations')), findsOneWidget);
      expect(_in(lin, find.text('83')), findsOneWidget);
      expect(find.text('82'), findsNothing);
    });

    testWidgets('ANL-01: all_skills_dash_when_mastery_is_unknown', (
      tester,
    ) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      final circles = find.byKey(const ValueKey('GEO.CIR'));
      expect(_in(circles, find.text('Circles')), findsOneWidget);
      expect(_in(circles, find.text('–')), findsOneWidget);
      expect(
        _in(circles, find.text('Not enough answers yet')),
        findsOneWidget,
      );
    });

    testWidgets('ANL-01: all_skills_dash_for_a_thin_skill_with_mastery', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            skills: const [
              SkillMastery(
                code: 'GEO.CIR',
                name: 'Circles',
                domain: 'Geometry',
                mastery: 12,
                attempts: 2,
                correct: 0,
                band: MasteryBand.thin,
              ),
            ],
          ),
          'c1',
        ),
      );

      final circles = find.byKey(const ValueKey('GEO.CIR'));
      expect(_in(circles, find.text('–')), findsOneWidget);
      expect(_in(circles, find.text('12')), findsNothing);
      expect(
        find.bySemanticsLabel('Circles, Not enough answers yet'),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('ANL-01: topics_show_solved_and_level', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.text('Topics'), findsOneWidget);
      expect(find.text('5 of 10 solved'), findsOneWidget);
      expect(find.text('1 of 8 solved'), findsOneWidget);
    });

    testWidgets('ANL-01: no_skills_state', (tester) async {
      await _pump(
        tester,
        SkillsLoaded(_overview(skills: const [], trend: const []), 'c1'),
      );

      expect(
        find.text('Skills appear once questions are tagged.'),
        findsOneWidget,
      );
      expect(find.text('12 of 40 questions solved'), findsOneWidget);
      expect(find.byKey(const ValueKey('skills-costly')), findsNothing);
      expect(find.text('Linear equations'), findsWidgets);
    });

    testWidgets('ANL-01: trend_is_weekly_mastery_with_current_value', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      expect(find.byKey(const ValueKey('mastery-trend-chart')), findsOneWidget);
      expect(find.text('Weekly mastery'), findsOneWidget);
      expect(find.textContaining('accuracy'), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('trend-current'))).data,
        '57 / 100',
      );
      expect(
        find.bySemanticsLabel(RegExp('Weekly mastery.*57')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('ANL-01: trend_has_pass_mark_line_with_label', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      final chart = tester.widget<LineChart>(find.byType(LineChart));
      final lines = chart.data.extraLinesData.horizontalLines;
      expect(lines, hasLength(1));
      expect(lines.single.y, 75);
      expect(chart.data.titlesData.leftTitles.sideTitles.interval, 50);
      expect(lines.single.label.show, isTrue);
      expect(
        lines.single.label.labelResolver(lines.single),
        'Quiz pass mark 75%',
      );
      expect(
        find.bySemanticsLabel(RegExp('Quiz pass mark 75%')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('ANL-01: trend_without_pass_mark_has_no_line', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            summary: const SkillsSummary(
              solved: 12,
              total: 40,
              gradedAnswers: 31,
              trendMinAnswers: 10,
            ),
          ),
          'c1',
        ),
      );

      final chart = tester.widget<LineChart>(find.byType(LineChart));
      expect(chart.data.extraLinesData.horizontalLines, isEmpty);
    });

    for (final passMark in [0, 101]) {
      testWidgets('ANL-01: out_of_range_pass_mark_$passMark has_no_line', (
        tester,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: MasteryTrendChart(
                points: skillsOverviewFixture.trend,
                passMark: passMark,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final chart = tester.widget<LineChart>(find.byType(LineChart));
        expect(chart.data.extraLinesData.horizontalLines, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('ANL-01: trend_single_point_is_thin', (tester) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            trend: [
              TrendPoint(weekStart: DateTime.utc(2026, 10, 19), mastery: 57),
            ],
          ),
          'c1',
        ),
      );

      expect(find.byKey(const ValueKey('mastery-trend-chart')), findsNothing);
      expect(find.byKey(const ValueKey('trend-current')), findsNothing);
      expect(find.text('Weekly mastery'), findsOneWidget);
      expect(find.text('Keep practising to see a trend.'), findsOneWidget);
    });

    testWidgets('ANL-01: trend_thin_counts_missing_answers', (tester) async {
      await _pump(
        tester,
        SkillsLoaded(
          _overview(
            trend: const [],
            summary: const SkillsSummary(
              solved: 1,
              total: 40,
              gradedAnswers: 6,
              trendMinAnswers: 10,
            ),
          ),
          'c1',
        ),
      );

      expect(find.byKey(const ValueKey('mastery-trend-chart')), findsNothing);
      expect(
        find.text('Answer 4 more questions to see a trend.'),
        findsOneWidget,
      );
    });

    testWidgets('ANL-01: wide_layout_puts_trend_beside_the_costly_block', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(skillsOverviewFixture, 'c1'),
        width: 1280,
      );

      final costly = tester.getRect(
        find.byKey(const ValueKey('skills-costly')),
      );
      final trend = tester.getRect(find.text('Weekly mastery'));
      final all = tester.getRect(find.text('All skills'));
      expect(trend.left, greaterThan(costly.right));
      expect(trend.top, lessThan(costly.bottom));
      expect(all.left, trend.left);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ANL-01: wide topics sit in two columns below All skills', (
      tester,
    ) async {
      await _pump(
        tester,
        SkillsLoaded(skillsOverviewFixture, 'c1'),
        width: 1280,
      );
      final first = tester.getTopLeft(find.byKey(const ValueKey('t1')));
      final second = tester.getTopLeft(find.byKey(const ValueKey('t2')));
      expect(first.dy, second.dy);
      expect(second.dx, greaterThan(first.dx));
      expect(
        first.dy,
        greaterThan(
          tester.getBottomRight(find.byKey(const ValueKey('GEO.CIR'))).dy,
        ),
      );
    });

    for (final (rowType, label) in [
      ('missed answers', 'Systems of equations, 4 missed of 7 answers, Weak'),
      (
        'all skills',
        'Systems of equations, 41 of 100, Weak, 50% correct \u00b7 45s avg',
      ),
      ('topics', 'Systems, 1 of 8 solved, Not enough answers yet'),
    ]) {
      testWidgets(
        'ANL-01: a linked $rowType row exposes one named tap button',
        (tester) async {
          final semantics = tester.ensureSemantics();
          try {
            await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));
            final row = find.bySemanticsLabel(label);
            expect(row, findsOneWidget);
            expect(
              tester.getSemantics(row),
              isSemantics(label: label, isButton: true, hasTapAction: true),
            );
          } finally {
            semantics.dispose();
          }
        },
      );
    }

    testWidgets('ANL-01: known skill and topic rows open their topic', (
      tester,
    ) async {
      for (final (key, id) in [
        ('ALG.SYS', 't2'),
        ('missed-ALG.SYS', 't2'),
        ('t1', 't1'),
      ]) {
        await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));
        final row = find.byKey(ValueKey(key));
        expect(_in(row, find.byIcon(AppIcons.next)), findsOneWidget);
        await tester.ensureVisible(row);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.text('topic:$id'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('ANL-01: a locked topic is not offered as a link', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final cubit = await _lockedTopicCubit();
        addTearDown(cubit.close);
        await _pump(tester, const SkillsLoading(), real: cubit);
        await tester.pumpAndSettle();

        for (final key in ['t2', 'ALG.SYS', 'missed-ALG.SYS']) {
          final row = find.byKey(ValueKey(key));
          expect(_in(row, find.byIcon(AppIcons.next)), findsNothing);
          expect(_in(row, find.byType(InkWell)), findsNothing);
        }
        final row = find.bySemanticsLabel(
          'Systems, 1 of 8 solved, Not enough answers yet, Locked',
        );
        expect(
          tester.getSemantics(row),
          isSemantics(isButton: false, hasTapAction: false),
        );
        expect(
          _in(find.byKey(const ValueKey('t1')), find.byIcon(AppIcons.next)),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('ANL-01: a missed skill name gets the width the ratio leaves', (
      tester,
    ) async {
      const name = 'Systems of two linear equations in two variables';
      final overview = _overview(
        skills: const [
          SkillMastery(
            code: 'ALG.SYS',
            name: name,
            domain: 'Algebra',
            mastery: 41,
            attempts: 7,
            correct: 3,
            band: MasteryBand.weak,
          ),
        ],
      );
      await _pump(tester, SkillsLoaded(overview, 'c1'));

      final row = find.byKey(const ValueKey('missed-ALG.SYS'));
      final nameRect = tester.getRect(_in(row, find.text(name)));
      final ratioRect = tester.getRect(_in(row, find.text('4 of 7')));
      expect(
        ratioRect.left - nameRect.right,
        moreOrLessEquals(AppSpace.s3, epsilon: 0.1),
      );

      await _pump(tester, SkillsLoaded(overview, 'c1'), textScale: 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ANL-01: phone_layout_is_one_column_in_order', (tester) async {
      await _pump(tester, SkillsLoaded(skillsOverviewFixture, 'c1'));

      double top(Finder f) => tester.getTopLeft(f).dy;
      final costly = top(find.byKey(const ValueKey('skills-costly')));
      final missed = top(find.text('Missed answers by skill'));
      final trend = top(find.text('Weekly mastery'));
      final all = top(find.text('All skills'));
      final topics = top(find.text('Topics'));
      expect(costly, lessThan(missed));
      expect(missed, lessThan(trend));
      expect(trend, lessThan(all));
      expect(all, lessThan(topics));
    });

    testWidgets('ANL-01: empty_state_copy', (tester) async {
      await _pump(tester, const SkillsEmpty());

      expect(
        find.text(
          'Answer a few practice questions and your skills show up '
          'here.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Go to your course'));
      await tester.pumpAndSettle();

      expect(find.text('courses page'), findsOneWidget);
    });

    testWidgets('PAY-02: web expired shows buy copy and both actions', (
      tester,
    ) async {
      await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.accessExpired)),
      );

      expect(find.text('Access ended'), findsOneWidget);
      expect(
        find.text(
          'Your access has ended. Buy the course again or enter an '
          'activation code.',
        ),
        findsOneWidget,
      );
      expect(find.text('Browse courses'), findsOneWidget);
      expect(find.text('Enter activation code'), findsOneWidget);
    });

    testWidgets('PAY-02: web expired Browse courses opens the catalogue', (
      tester,
    ) async {
      await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.accessExpired)),
      );

      await tester.tap(find.text('Browse courses'));
      await tester.pumpAndSettle();

      expect(find.text('catalogue page'), findsOneWidget);
    });

    testWidgets('PAY-02: web expired activation code opens the form', (
      tester,
    ) async {
      await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.accessExpired)),
      );

      await tester.tap(find.text('Enter activation code'));
      await tester.pumpAndSettle();

      expect(find.text('activation form'), findsOneWidget);
    });

    testWidgets('PAY-02: access app expired keeps copy and Retry only', (
      tester,
    ) async {
      final cubit = await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.accessExpired)),
        accessApp: true,
      );

      expect(find.text('Access ended'), findsOneWidget);
      expect(
        find.text('Your access has ended. Contact your teacher.'),
        findsOneWidget,
      );
      expect(find.text('Browse courses'), findsNothing);
      expect(find.text('Enter activation code'), findsNothing);
      await tester.tap(find.text('Retry'));
      verify(cubit.retry).called(1);
    });

    testWidgets('ANL-01: not_enrolled_offers_activation', (tester) async {
      await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.notEnrolled)),
      );

      expect(find.text('No course yet'), findsOneWidget);
      await tester.tap(find.text('Enter activation code'));
      await tester.pumpAndSettle();
      expect(find.text('activation form'), findsOneWidget);
    });

    testWidgets('ACC-02: access app not enrolled shows only the neutral text', (
      tester,
    ) async {
      await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.notEnrolled)),
        accessApp: true,
      );
      expect(find.text('No active courses on this account'), findsOneWidget);
      expect(find.text('Enter activation code'), findsNothing);
      expect(find.text('Browse courses'), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('ANL-01: network_error_retries', (tester) async {
      final cubit = await _pump(
        tester,
        const SkillsFailed(AppError(ErrorCodes.network)),
      );

      expect(find.text("Couldn't load your skills"), findsOneWidget);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      verify(cubit.retry).called(1);
    });

    testWidgets('ANL-01: reduced_motion_bars_static', (tester) async {
      // No domains, so only the missed-answer bars grow.
      await _pump(tester, SkillsLoaded(_overview(), 'c1'), reduced: true);

      final fills = tester
          .widgetList<FractionallySizedBox>(
            find.byKey(const ValueKey('growing-bar-fill')),
          )
          .map((fill) => fill.widthFactor)
          .toList();
      expect(fills, [4 / 7, 1 / 9, 1 / 2]);
    });

    testWidgets('ANL-01: bars_grow_when_motion_is_on', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: GrowingBar(value: .8, color: Colors.blue, index: 3),
          ),
        ),
      );
      double factor() => tester
          .widget<FractionallySizedBox>(
            find.byKey(const ValueKey('growing-bar-fill')),
          )
          .widthFactor!;

      expect(factor(), 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(factor(), lessThan(.8));
      await tester.pumpAndSettle();
      expect(factor(), closeTo(.8, 1e-9));
    });

    for (final width in [360.0, 1280.0]) {
      for (final state in <(String, SkillsState)>[
        ('loaded', SkillsLoaded(skillsOverviewFixture, 'c1')),
        ('empty', const SkillsEmpty()),
        ('failed', const SkillsFailed(AppError(ErrorCodes.network))),
      ]) {
        testWidgets(
          'ANL-01: no_overflow_${width.toInt()}_text2x ${state.$1}',
          (tester) async {
            await _pump(
              tester,
              state.$2,
              width: width,
              reduced: true,
              textScale: 2,
            );

            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
