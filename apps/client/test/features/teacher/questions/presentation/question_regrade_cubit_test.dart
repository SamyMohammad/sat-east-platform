import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/question_save_result.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_state.dart';

import '../bank_fixtures.dart';
import '../editor_fixtures.dart';

const _preview = RegradePreview(
  version: 2,
  students: 3,
  attempts: 4,
  newPasses: 1,
);

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeEditorRepository repo;
  late QuestionEditorCubit editor;
  late QuestionRegradeCubit regrade;
  late StreamSubscription<Object?> sub;
  setUp(() {
    repo = FakeEditorRepository()..previewResult = const Success(_preview);
    editor = QuestionEditorCubit(repo, FakeBankRepository());
    regrade = QuestionRegradeCubit(repo);
    sub = editor.stream.listen(regrade.sync);
  });
  tearDown(() async {
    await sub.cancel();
    await editor.close();
    await regrade.close();
  });

  test(
    'GRD-04: reads the preview after loading an existing question',
    () async {
      await editor.load('q1');
      await _settle();
      expect(repo.previews, ['q1']);
      expect(regrade.state, const RegradeReady(_preview));
    },
  );

  test('GRD-04: a new unsaved question reads nothing', () async {
    await editor.load();
    await _settle();
    expect(repo.previews, isEmpty);
    expect(regrade.state, const RegradeHidden());
  });

  test('GRD-04: no attempts keeps the banner hidden', () async {
    repo.previewResult = const Success(
      RegradePreview(version: 2, students: 0, attempts: 0, newPasses: 0),
    );
    await editor.load('q1');
    await _settle();
    expect(regrade.state, const RegradeHidden());
  });

  test('GRD-04: reads again after a successful save', () async {
    await editor.load('q1');
    await _settle();
    repo.previewResult = const Success(
      RegradePreview(version: 3, students: 1, attempts: 1, newPasses: 0),
    );
    editor.editContent(stemMd: 'Solve y.');
    await _settle();
    expect(regrade.state, const RegradeHidden());
    await editor.save();
    await _settle();
    expect(repo.previews, ['q1', 'q1']);
    expect(
      regrade.state,
      const RegradeReady(
        RegradePreview(version: 3, students: 1, attempts: 1, newPasses: 0),
      ),
    );
  });

  test('GRD-04: the first save of a new question reads its preview', () async {
    repo
      ..previewResult = const Success(
        RegradePreview(version: 1, students: 0, attempts: 2, newPasses: 0),
      )
      ..saveResult = const Success(QuestionSaved(id: 'n1', version: 1));
    await editor.load();
    editor.editContent(stemMd: 'Solve x.');
    await editor.save();
    await _settle();
    expect(repo.previews, ['n1']);
    expect(regrade.state, isA<RegradeReady>());
  });

  test('GRD-04: unsaved edits hide it and discarding restores it without a '
      'new request', () async {
    await editor.load('q1');
    await _settle();
    editor.editContent(stemMd: 'Solve y.');
    await _settle();
    expect(regrade.state, const RegradeHidden());
    editor.discard();
    await _settle();
    expect(regrade.state, const RegradeReady(_preview));
    expect(repo.previews, ['q1']);
  });

  test('GRD-04: keystrokes do not fetch again', () async {
    await editor.load('q1');
    await _settle();
    editor
      ..editContent(stemMd: 'a')
      ..editContent(stemMd: 'ab')
      ..editContent(stemMd: 'abc');
    await _settle();
    expect(repo.previews, ['q1']);
  });

  test('GRD-04: a conflict hides it', () async {
    await editor.load('q1');
    await _settle();
    repo.saveResult = const Failure(AppError('version_conflict'));
    editor.editContent(stemMd: 'Solve y.');
    await editor.save();
    await _settle();
    expect(editor.state.conflict, isTrue);
    expect(regrade.state, const RegradeHidden());
  });

  test('GRD-04: saving hides it', () async {
    await editor.load('q1');
    await _settle();
    final pending = Completer<Result<QuestionSaveResult>>();
    repo.pendingSave = pending.future;
    editor.editContent(stemMd: 'Solve y.');
    final saving = editor.save();
    await _settle();
    expect(regrade.state, const RegradeHidden());
    pending.complete(const Success(QuestionSaved(id: 'q1', version: 3)));
    await saving;
  });

  test('GRD-04: a preview from before edits started is dropped', () async {
    final pending = Completer<Result<RegradePreview>>();
    repo.pendingPreview = pending.future;
    await editor.load('q1');
    await _settle();
    expect(regrade.state, const RegradeLoading());
    editor.editContent(stemMd: 'Solve y.');
    await _settle();
    pending.complete(const Success(_preview));
    await _settle();
    expect(regrade.state, const RegradeHidden());
    repo.pendingPreview = null;
    editor.discard();
    await _settle();
    expect(repo.previews, ['q1', 'q1']);
    expect(regrade.state, const RegradeReady(_preview));
  });

  test('GRD-04: a preview of another question load is dropped', () async {
    final pending = Completer<Result<RegradePreview>>();
    repo.pendingPreview = pending.future;
    await editor.load('q1');
    await _settle();
    repo
      ..pendingPreview = null
      ..previewResult = const Success(
        RegradePreview(version: 2, students: 9, attempts: 9, newPasses: 0),
      );
    await editor.load('q1');
    await _settle();
    pending.complete(const Success(_preview));
    await _settle();
    expect((regrade.state as RegradeReady).preview.students, 9);
  });

  test('GRD-04: a response after close is ignored', () async {
    final pending = Completer<Result<RegradePreview>>();
    repo.pendingPreview = pending.future;
    await editor.load('q1');
    await _settle();
    await regrade.close();
    pending.complete(const Success(_preview));
    await _settle();
    expect(regrade.state, const RegradeLoading());
  });

  test('GRD-04: a preview of another version asks for a reload', () async {
    repo.previewResult = const Success(
      RegradePreview(version: 5, students: 1, attempts: 1, newPasses: 0),
    );
    await editor.load('q1');
    await _settle();
    expect(regrade.state, const RegradeFailed(RegradeFailure.changed));
  });

  test('GRD-04: a failed preview can retry', () async {
    repo.previewResult = const Failure(AppError('network'));
    await editor.load('q1');
    await _settle();
    expect(
      regrade.state,
      const RegradeFailed(RegradeFailure.preview, AppError('network')),
    );
    repo.previewResult = const Success(_preview);
    await regrade.refresh();
    expect(regrade.state, const RegradeReady(_preview));
    expect(repo.previews, ['q1', 'q1']);
  });

  test('GRD-04: regrade sends the preview version and finishes', () async {
    await editor.load('q1');
    await _settle();
    final pending = Completer<Result<RegradeResult>>();
    repo.pendingRegrade = pending.future;
    final first = regrade.regrade();
    await _settle();
    expect(regrade.state, const RegradeRunning(_preview));
    await regrade.regrade();
    expect(repo.regrades, [('q1', 2)]);
    pending.complete(
      const Success(RegradeResult(students: 3, attempts: 4, newPasses: 1)),
    );
    await first;
    expect(
      regrade.state,
      const RegradeDone(
        RegradeResult(students: 3, attempts: 4, newPasses: 1),
      ),
    );
  });

  test('GRD-04: a version conflict asks for a reload', () async {
    await editor.load('q1');
    await _settle();
    repo.regradeResult = const Failure(AppError('version_conflict'));
    await regrade.regrade();
    expect(regrade.state, const RegradeFailed(RegradeFailure.changed));
  });

  test('GRD-04: a failed regrade keeps editing usable and retries through a '
      'fresh preview', () async {
    await editor.load('q1');
    await _settle();
    repo.regradeResult = const Failure(AppError('network'));
    await regrade.regrade();
    expect(
      regrade.state,
      const RegradeFailed(RegradeFailure.regrade, AppError('network')),
    );
    editor.editContent(stemMd: 'Still editable.');
    expect(editor.state.isDirty, isTrue);
    editor.discard();
    await _settle();
    await regrade.refresh();
    expect(repo.previews, ['q1', 'q1']);
    expect(regrade.state, const RegradeReady(_preview));
    expect(repo.regrades, hasLength(1));
  });

  test('GRD-04: nothing left to regrade is a done state', () async {
    await editor.load('q1');
    await _settle();
    repo.regradeResult = const Success(
      RegradeResult(students: 0, attempts: 0, newPasses: 0),
    );
    await regrade.regrade();
    expect(regrade.state, isA<RegradeDone>());
  });

  test('GRD-04: regrade needs a ready preview', () async {
    await regrade.regrade();
    expect(repo.regrades, isEmpty);
  });
}
