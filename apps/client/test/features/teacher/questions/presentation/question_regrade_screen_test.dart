import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/regrade_copy.dart';

import '../../review/review_fixtures.dart';
import '../bank_fixtures.dart';
import '../editor_fixtures.dart';
import 'question_editor_screen_test.dart' show pumpEditor;

const _three = RegradePreview(
  version: 2,
  students: 3,
  attempts: 4,
  newPasses: 1,
);
const _bannerText =
    '3 students would gain marks with this key. 1 would pass the quiz.';

Future<FakeEditorRepository> _pump(
  WidgetTester tester, {
  RegradePreview? preview = _three,
  double width = 1280,
}) async {
  final repo = FakeEditorRepository();
  if (preview != null) repo.previewResult = Success(preview);
  await pumpEditor(
    tester,
    QuestionEditorCubit(repo, FakeBankRepository()),
    width: width,
    regrade: QuestionRegradeCubit(repo),
  );
  return repo;
}

void main() {
  setUp(registerReviewFakes);
  tearDown(unregisterReviewFakes);
  test('GRD-04: copy handles singular, plural and no new passes', () {
    expect(
      RegradeCopy.preview(
        const RegradePreview(
          version: 1,
          students: 1,
          attempts: 1,
          newPasses: 0,
        ),
      ),
      '1 student would gain marks with this key.',
    );
    expect(RegradeCopy.preview(_three), _bannerText);
    expect(
      RegradeCopy.done(
        const RegradeResult(students: 1, attempts: 1, newPasses: 1),
      ),
      'Regraded 1 attempt for 1 student. 1 now passes the quiz.',
    );
    expect(
      RegradeCopy.done(
        const RegradeResult(students: 0, attempts: 0, newPasses: 0),
      ),
      RegradeCopy.nothingLeft,
    );
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('GRD-04: banner shows counts and Regrade at $width', (
      tester,
    ) async {
      await _pump(tester, width: width);
      expect(find.text(_bannerText), findsOneWidget);
      expect(find.text('Regrade'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('GRD-04: banner has no overflow at 360 and 2x text', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, width: 360);
    expect(find.text(_bannerText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('GRD-04: banner is hidden with no attempts', (tester) async {
    await _pump(
      tester,
      preview: const RegradePreview(
        version: 2,
        students: 0,
        attempts: 0,
        newPasses: 0,
      ),
    );
    expect(find.text('Regrade'), findsNothing);
  });

  testWidgets('GRD-04: new question shows no banner and reads nothing', (
    tester,
  ) async {
    final repo = FakeEditorRepository()..previewResult = const Success(_three);
    await pumpEditor(
      tester,
      QuestionEditorCubit(repo, FakeBankRepository()),
      create: true,
      regrade: QuestionRegradeCubit(repo),
    );
    expect(repo.previews, isEmpty);
    expect(find.text('Regrade'), findsNothing);
  });

  testWidgets('GRD-04: unsaved edits hide it and Discard brings it back', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await tester.enterText(
      find.byKey(const ValueKey('editor-stem_md')),
      'Changed',
    );
    await tester.pumpAndSettle();
    expect(find.text(_bannerText), findsNothing);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text(_bannerText), findsOneWidget);
    expect(repo.previews, hasLength(1));
  });

  testWidgets('GRD-04: confirm dialog can be cancelled', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('Regrade'));
    await tester.pumpAndSettle();
    expect(find.text(RegradeCopy.dialogBody), findsOneWidget);
    expect(find.textContaining('cannot be undone'), findsOneWidget);
    expect(find.textContaining('reordered the choices'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.regrades, isEmpty);
    expect(find.text(_bannerText), findsOneWidget);
  });

  testWidgets('GRD-04: confirming regrades with the preview version', (
    tester,
  ) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('Regrade'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Regrade'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.regrades, [('q1', 2)]);
    expect(
      find.text('Regraded 4 attempts for 3 students. 1 now passes the quiz.'),
      findsOneWidget,
    );
  });

  testWidgets('GRD-04: a version conflict offers Reload', (tester) async {
    final repo = await _pump(tester);
    repo.regradeResult = const Failure(AppError('version_conflict'));
    await tester.tap(find.text('Regrade'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Regrade'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(RegradeCopy.changed), findsOneWidget);
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(repo.gets, ['q1', 'q1']);
    expect(find.text(_bannerText), findsOneWidget);
  });

  testWidgets('GRD-04: a failed preview can retry and editing still works', (
    tester,
  ) async {
    final repo = FakeEditorRepository()
      ..previewResult = const Failure(AppError('network'));
    await pumpEditor(
      tester,
      QuestionEditorCubit(repo, FakeBankRepository()),
      regrade: QuestionRegradeCubit(repo),
    );
    expect(find.text(RegradeCopy.previewFailed), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('editor-stem_md')),
      'Still editable',
    );
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    repo.previewResult = const Success(_three);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text(_bannerText), findsOneWidget);
    expect(repo.previews, hasLength(2));
  });
}
