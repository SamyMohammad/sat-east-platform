// Keep the SDK / third-party / project import groups required by AGENTS.md.
// ignore_for_file: directives_ordering

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_theme.dart';
import 'package:sat_east_client/features/attempt_review/data/datasources/attempt_review_remote_data_source.dart';
import 'package:sat_east_client/features/attempt_review/data/models/attempt_review_model.dart';
import 'package:sat_east_client/features/attempt_review/data/repositories/attempt_review_repository_impl.dart';
import 'package:sat_east_client/features/attempt_review/domain/entities/attempt_review.dart';
import 'package:sat_east_client/features/attempt_review/presentation/attempt_review_copy.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_cubit.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_state.dart';
import 'package:sat_east_client/features/attempt_review/presentation/screens/attempt_review_screen.dart';
import 'package:sat_east_client/features/homework/presentation/homework_copy.dart';
import 'package:sat_east_client/shared/widgets/choice_tile.dart';
import 'package:sat_east_client/shared/widgets/review_question_card.dart';

import '../../core/fakes/fake_rpc.dart';
import 'review_fixture.dart';

void main() {
  test('ANL-02: attempt_review_parses_summary_skills', () {
    final review = attemptReviewFromJson(reviewPayload());
    expect(review.skills, const [
      SkillResult(code: 'ALG', name: 'Linear equations', correct: 2, total: 3),
      SkillResult(code: 'QUAD', name: 'Quadratics', correct: 1, total: 2),
    ]);
    final payload = reviewPayload();
    (payload['summary']! as Map<String, Object?>).remove('skills');
    expect(review, isNot(attemptReviewFromJson(payload)));
  });
  test('ANL-02: attempt_review_missing_skills_is_empty', () {
    final payload = reviewPayload();
    (payload['summary']! as Map<String, Object?>).remove('skills');
    expect(attemptReviewFromJson(payload).skills, isEmpty);
  });
  for (final invalid in <Object?>[
    null,
    {},
    [null],
    [
      {'code': 'ALG', 'name': 'Algebra', 'correct': 3, 'total': 2},
    ],
  ]) {
    test('ANL-02: attempt_review_rejects_invalid_skills $invalid', () {
      final payload = reviewPayload();
      (payload['summary']! as Map<String, Object?>)['skills'] = invalid;
      expect(() => attemptReviewFromJson(payload), throwsFormatException);
    });
  }
  for (final hasSkills in [true, false]) {
    testWidgets(
      hasSkills
          ? 'ANL-02: review_screen_shows_by_skill'
          : 'ANL-02: review_screen_hides_by_skill_when_empty',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final payload = reviewPayload();
        if (!hasSkills) {
          (payload['summary']! as Map<String, Object?>)['skills'] = <Object?>[];
        }
        final rpc = FakeRpc()..response = payload;
        final cubit = AttemptReviewCubit(
          AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
        );
        addTearDown(cubit.close);
        await cubit.load('hw1');
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: BlocProvider.value(
                value: cubit,
                child: const AttemptReviewView(attemptId: 'hw1'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('By skill'),
          hasSkills ? findsOneWidget : findsNothing,
        );
        if (hasSkills) {
          expect(find.text('Linear equations'), findsOneWidget);
          expect(find.text('2 of 3'), findsOneWidget);
          expect(
            tester.getSemantics(find.text('2 of 3')).label,
            'Linear equations, 2 of 3 correct',
          );
          expect(
            tester.getTopLeft(find.text('By skill')).dy,
            lessThan(tester.getTopLeft(find.text('Question 1')).dy),
          );
        }
        semantics.dispose();
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('review_card_shows_icon_and_word', (tester) async {
    final rpc = FakeRpc()..response = reviewPayload();
    final cubit = AttemptReviewCubit(
      AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
    );
    addTearDown(cubit.close);
    await cubit.load('hw1');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const AttemptReviewView(attemptId: 'hw1'),
          ),
        ),
      ),
    );
    expect(find.text('Incorrect'), findsOneWidget);
    expect(find.byIcon(AppIcons.incorrect), findsOneWidget);
  });
  for (final (pct, expected) in [(8.33, '8%'), (8.5, '9%'), (70.0, '70%')]) {
    test('PRC-02: scores round $pct to a whole percent', () {
      expect(AttemptReviewCopy.score(1, 12, pct), '1 / 12 \u00b7 $expected');
      expect(HomeworkCopy.submitted(pct), 'Submitted \u00b7 $expected');
    });
  }
  test('PRC-02: submitted review parses score, key and explanation', () {
    final review = attemptReviewFromJson(reviewPayload());
    expect(review.scoreRaw, 14);
    expect(review.scorePct, 70);
    expect(review.passMark, isNull);
    expect(review.passed, isNull);
    expect(review.questions.single.key, 'B');
    expect(review.questions.single.explanationMd, r'Because \(x=1\).');
  });
  test('PRC-03: hidden keys are discarded even in an unexpected payload', () {
    final review = attemptReviewFromJson(reviewPayload(visible: false));
    expect(review.keysVisible, isFalse);
    expect(review.questions.single.key, isNull);
    expect(review.questions.single.explanationMd, isNull);
  });
  test('PRC-02: cubit calls review RPC and exposes loaded state', () async {
    final rpc = FakeRpc()..response = reviewPayload();
    final cubit = AttemptReviewCubit(
      AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
    );
    addTearDown(cubit.close);
    final states = <AttemptReviewState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);
    await cubit.load('hw1');
    await Future<void>.delayed(Duration.zero);
    expect(states.last, isA<AttemptReviewLoaded>());
    expect(rpc.calls.single.$1, 'get_attempt_review');
    expect(rpc.calls.single.$2, {'p_attempt_id': 'hw1'});
  });
  test('PRC-03: review errors propagate cleanly', () async {
    final rpc = FakeRpc()
      ..error = const PostgrestException(message: 'attempt_not_submitted');
    final cubit = AttemptReviewCubit(
      AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
    );
    addTearDown(cubit.close);
    await cubit.load('hw1');
    expect(
      (cubit.state as AttemptReviewFailed).error.code,
      ErrorCodes.attemptNotSubmitted,
    );
    rpc
      ..error = null
      ..response = {'summary': 'invalid'};
    await cubit.load('hw1');
    expect(
      (cubit.state as AttemptReviewFailed).error.code,
      ErrorCodes.internal,
    );
  });
  for (final width in [360.0, 1280.0]) {
    for (final visible in [true, false]) {
      testWidgets('PRC-02: review visibility $visible at $width', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final payload = reviewPayload(visible: visible);
        (payload['summary']! as Map<String, Object?>).addAll({
          'score_raw': 1,
          'score_total': 12,
          'score_pct': 8.33,
        });
        final rpc = FakeRpc()..response = payload;
        final cubit = AttemptReviewCubit(
          AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
        );
        addTearDown(cubit.close);
        await cubit.load('hw1');
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: Scaffold(
              body: BlocProvider.value(
                value: cubit,
                child: const AttemptReviewView(attemptId: 'hw1'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 / 12 \u00b7 8%'), findsOneWidget);
        // The key is named on its own choice, not in a row underneath.
        expect(
          find.descendant(
            of: find.byType(ChoiceTile),
            matching: find.text('Correct answer'),
          ),
          visible ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Explanation'),
          visible ? findsOneWidget : findsNothing,
        );
        expect(
          find.text('Incorrect'),
          findsOneWidget,
        );
        for (final (label, value) in [
          ('My answer', 'A'),
          if (visible) ('Explanation', r'Because \(x=1\).'),
        ]) {
          final labelFinder = find.text(label);
          final text = tester.widget<Text>(labelFinder);
          final context = tester.element(labelFinder);
          expect(
            text.style,
            Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          );
          // Label and value share a row from 600 px; they stack below it.
          final row = find
              .ancestor(
                of: labelFinder,
                matching: find.byType(width >= 600 ? Row : Column),
              )
              .first;
          expect(
            find.descendant(
              of: row,
              matching: find.byWidgetPredicate(
                (widget) => widget is MathText && widget.source == value,
              ),
            ),
            findsOneWidget,
          );
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
  Future<void> pumpReport(
    WidgetTester tester,
    Map<String, Object?> payload, {
    String? topicTitle,
    double width = 1280,
  }) async {
    tester.view.physicalSize = Size(width, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rpc = FakeRpc()..response = payload;
    final cubit = AttemptReviewCubit(
      AttemptReviewRepositoryImpl(AttemptReviewRemoteDataSource(rpc.call)),
    );
    addTearDown(cubit.close);
    await cubit.load('a1');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: AttemptReviewView(
              attemptId: 'a1',
              topicTitle: topicTitle,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('PRC-02: the group headings start where the cards do', (
    tester,
  ) async {
    await pumpReport(tester, reviewPayload(), width: 1264);

    expect(
      tester.getTopLeft(find.text('Incorrect or unanswered (1)')).dx,
      tester.getTopLeft(find.byType(ReviewQuestionCard).first).dx,
    );
  });

  testWidgets('PRC-02: wrong questions come first, numbers kept', (
    tester,
  ) async {
    final payload = reviewPayload();
    final questions = payload['questions']! as List<Object?>;
    final wrong = questions.single! as Map<String, Object?>;
    payload['questions'] = [
      {...wrong, 'id': 'q0', 'my_answer': 'B', 'is_correct': true},
      wrong,
    ];
    await pumpReport(tester, payload);
    final missed = find.text('Incorrect or unanswered (1)');
    final right = find.text('Correct (1)');
    expect(missed, findsOneWidget);
    expect(right, findsOneWidget);
    expect(
      tester.getTopLeft(missed).dy,
      lessThan(tester.getTopLeft(find.text('Question 2')).dy),
    );
    expect(
      tester.getTopLeft(find.text('Question 2')).dy,
      lessThan(tester.getTopLeft(right).dy),
    );
    expect(
      tester.getTopLeft(right).dy,
      lessThan(tester.getTopLeft(find.text('Question 1')).dy),
    );
  });

  testWidgets('PRC-02: the report title names the topic when known', (
    tester,
  ) async {
    await pumpReport(tester, reviewPayload(), topicTitle: '1.1 Algebra');
    expect(find.text('Attempt report \u00b7 1.1 Algebra'), findsOneWidget);
  });

  testWidgets('PRC-02: the report title is generic without a topic', (
    tester,
  ) async {
    await pumpReport(tester, reviewPayload());
    expect(find.text('Attempt report'), findsOneWidget);
  });

  group('GRD-04: regraded line', () {
    Map<String, Object?> payload(Object? regraded, {bool omit = false}) {
      final p = reviewPayload();
      final summary = p['summary']! as Map<String, Object?>;
      if (!omit) summary['regraded'] = regraded;
      return p;
    }

    test('GRD-04: missing key and null both mean not regraded', () {
      expect(attemptReviewFromJson(payload(null, omit: true)).regraded, isNull);
      expect(attemptReviewFromJson(payload(null)).regraded, isNull);
    });
    test('GRD-04: parses the marks before the fix', () {
      final review = attemptReviewFromJson(
        payload({'from_raw': 12, 'from_pct': 60}),
      );
      expect(review.regraded, const RegradedFrom(raw: 12, pct: 60));
    });
    for (final bad in <Object?>[
      'x',
      {'from_raw': 12},
      {'from_raw': -1, 'from_pct': 60},
      {'from_raw': 12, 'from_pct': 120},
      {'from_raw': '12', 'from_pct': 60},
    ]) {
      test('GRD-04: malformed $bad throws', () {
        expect(
          () => attemptReviewFromJson(payload(bad)),
          throwsFormatException,
        );
      });
    }
    test('GRD-04: copy names both percentages', () {
      expect(
        AttemptReviewCopy.regraded(
          fromRaw: 12,
          fromPct: 60,
          raw: 14,
          total: 20,
          pct: 70,
        ),
        'Your score went up from 60% to 70% after a question was corrected.',
      );
    });
    test('GRD-04: equal rounded percentages fall back to raw counts', () {
      expect(
        AttemptReviewCopy.regraded(
          fromRaw: 8,
          fromPct: 66.7,
          raw: 9,
          total: 12,
          pct: 67.2,
        ),
        'Your score went up from 8 to 9 out of 12 after a question was '
        'corrected.',
      );
    });
    for (final width in [360.0, 1280.0]) {
      for (final regraded in [true, false]) {
        testWidgets('GRD-04: line present=$regraded at $width and 2x text', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 800);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final rpc = FakeRpc()
            ..response = payload(
              regraded ? {'from_raw': 12, 'from_pct': 60} : null,
            );
          final cubit = AttemptReviewCubit(
            AttemptReviewRepositoryImpl(
              AttemptReviewRemoteDataSource(rpc.call),
            ),
          );
          addTearDown(cubit.close);
          await cubit.load('a1');
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.light(),
              home: Scaffold(
                body: BlocProvider.value(
                  value: cubit,
                  child: const AttemptReviewView(attemptId: 'a1'),
                ),
              ),
            ),
          );
          await tester.pump();
          expect(
            find.text(
              'Your score went up from 60% to 70% after a question was '
              'corrected.',
            ),
            regraded ? findsOneWidget : findsNothing,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
