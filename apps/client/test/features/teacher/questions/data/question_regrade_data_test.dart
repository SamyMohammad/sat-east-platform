import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/questions/data/datasources/question_editor_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/questions/data/models/regrade_models.dart';
import 'package:sat_east_client/features/teacher/questions/data/repositories/question_editor_repository_impl.dart';
import 'package:sat_east_client/features/teacher/questions/domain/entities/regrade.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/fakes/fake_rpc.dart';

void main() {
  const previewJson = {
    'version': 4,
    'students': 3,
    'attempts': 5,
    'new_passes': 1,
  };
  test('GRD-04: preview model parses the server shape', () {
    expect(
      regradePreviewFromJson(previewJson),
      const RegradePreview(
        version: 4,
        students: 3,
        attempts: 5,
        newPasses: 1,
      ),
    );
  });
  test('GRD-04: result model parses the server shape', () {
    expect(
      regradeResultFromJson(const {
        'students': 1,
        'attempts': 2,
        'new_passes': 0,
      }),
      const RegradeResult(students: 1, attempts: 2, newPasses: 0),
    );
  });
  for (final bad in <Object?>[
    null,
    'x',
    {...previewJson, 'version': 0},
    {...previewJson, 'students': -1},
    {...previewJson, 'attempts': '5'},
    {'version': 1, 'students': 1, 'attempts': 1},
  ]) {
    test('GRD-04: malformed payload $bad is rejected', () {
      expect(() => regradePreviewFromJson(bad), throwsFormatException);
    });
  }
  test('GRD-04: preview and regrade RPC params', () async {
    final rpc = FakeRpc()..response = previewJson;
    final repo = QuestionEditorRepositoryImpl(
      QuestionEditorRemoteDataSource(rpc.call),
    );
    expect(await repo.regradePreview('q1'), isA<Success<RegradePreview>>());
    expect(rpc.calls.single.$1, 'teacher_regrade_preview');
    expect(rpc.calls.single.$2, {'p_question_id': 'q1'});
    rpc.response = {'students': 3, 'attempts': 5, 'new_passes': 1};
    expect(await repo.regrade('q1', 4), isA<Success<RegradeResult>>());
    expect(rpc.calls.last.$1, 'teacher_regrade_question');
    expect(rpc.calls.last.$2, {'p_question_id': 'q1', 'p_expected_version': 4});
  });
  for (final code in ['version_conflict', 'forbidden', 'invalid_input']) {
    test('GRD-04: maps $code', () async {
      final rpc = FakeRpc()..error = PostgrestException(message: code);
      final repo = QuestionEditorRepositoryImpl(
        QuestionEditorRemoteDataSource(rpc.call),
      );
      expect(((await repo.regrade('q1', 4)) as Failure).error.code, code);
      expect(((await repo.regradePreview('q1')) as Failure).error.code, code);
    });
  }
  test('GRD-04: a malformed response is an internal error', () async {
    final rpc = FakeRpc()..response = {'version': 'x'};
    final repo = QuestionEditorRepositoryImpl(
      QuestionEditorRemoteDataSource(rpc.call),
    );
    expect(
      ((await repo.regradePreview('q1')) as Failure).error.code,
      'internal',
    );
  });
}
