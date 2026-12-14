import 'dart:async';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/code_batch_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_cubit.dart';

import '../course_builder/builder_fixtures.dart';

/// One batch row of `teacher_list_code_batches`; override any key.
Map<String, Object?> batchJson({
  String id = 'b1',
  Map<String, Object?> extra = const {},
}) => {
  'batch_id': id,
  'course_id': 'c1',
  'course_title': 'SAT Math',
  'note': 'Spring class',
  'created_at': '2026-12-05T10:00:00Z',
  'code_count': 25,
  'redeemed_count': 7,
  ...extra,
};

CodeBatch batch({String id = 'b1', Map<String, Object?> extra = const {}}) =>
    codeBatchFromJson(batchJson(id: id, extra: extra));

/// One code row of `teacher_get_code_batch`.
Map<String, Object?> codeJson({
  String id = 'k1',
  String code = 'ABCDEFGH2345',
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'code': code,
  'redeemed_at': null,
  'student_name': null,
  'student_email': null,
  ...extra,
};

Map<String, Object?> redeemedCodeJson({
  String id = 'k0',
  String code = 'JKMNPQRS6789',
  Object? name = 'Sara Ali',
  Object? email = 'sara@example.com',
}) => codeJson(
  id: id,
  code: code,
  extra: {
    'redeemed_at': '2026-12-08T09:00:00Z',
    'student_name': name,
    'student_email': email,
  },
);

Map<String, Object?> detailJson({
  List<Map<String, Object?>>? codes,
  Map<String, Object?>? batchRow,
}) => {
  'batch': batchRow ?? batchJson(),
  'codes':
      codes ??
      [
        redeemedCodeJson(),
        codeJson(),
        codeJson(id: 'k2', code: 'TUVWXYZ23456'),
      ],
};

CodeBatchDetail detail({
  List<Map<String, Object?>>? codes,
  Map<String, Object?>? batchRow,
}) => codeBatchDetailFromJson(detailJson(codes: codes, batchRow: batchRow));

Map<String, Object?> pageJson({
  List<Map<String, Object?>>? rows,
  int total = 1,
  int page = 1,
  int pageSize = 20,
  int maxCount = 100,
}) => {
  'total': total,
  'page': page,
  'page_size': pageSize,
  'max_count': maxCount,
  'rows': rows ?? [batchJson()],
};

CodeBatchesPage pageOf({
  List<Map<String, Object?>>? rows,
  int total = 1,
  int page = 1,
  int pageSize = 20,
  int maxCount = 100,
}) => codeBatchesPageFromJson(
  pageJson(
    rows: rows,
    total: total,
    page: page,
    pageSize: pageSize,
    maxCount: maxCount,
  ),
);

class FakeActivationCodesRepository implements ActivationCodesRepository {
  CodeBatchesPage? firstPage;
  final Map<int, CodeBatchesPage> pages = {};
  AppError? listError;
  Completer<Result<CodeBatchesPage>>? listGate;
  final listCalls = <int>[];

  CodeBatchDetail? batchDetail;
  AppError? batchError;
  Completer<Result<CodeBatchDetail>>? batchGate;
  final batchCalls = <String>[];

  Result<String> generateResult = const Success('b-new');
  Completer<Result<String>>? generateGate;
  final generated = <({String courseId, int count, String label})>[];

  @override
  Future<Result<CodeBatchesPage>> listBatches(int page) {
    listCalls.add(page);
    final gate = listGate;
    if (gate != null) return gate.future;
    final error = listError;
    if (error != null) return Future.value(Failure(error));
    return Future.value(Success(pages[page] ?? firstPage ?? pageOf()));
  }

  @override
  Future<Result<CodeBatchDetail>> getBatch(String id) {
    batchCalls.add(id);
    final gate = batchGate;
    if (gate != null) return gate.future;
    final error = batchError;
    if (error != null) return Future.value(Failure(error));
    return Future.value(Success(batchDetail ?? detail()));
  }

  @override
  Future<Result<String>> generate({
    required String courseId,
    required int count,
    required String label,
  }) {
    generated.add((courseId: courseId, count: count, label: label));
    return generateGate?.future ?? Future.value(generateResult);
  }
}

void registerCodesFakes({
  FakeActivationCodesRepository? repository,
  FakeBuilderRepository? courses,
}) {
  final repo = repository ?? FakeActivationCodesRepository();
  final builder = courses ?? FakeBuilderRepository();
  getIt
    ..registerFactory<CodeBatchesCubit>(() => CodeBatchesCubit(repo))
    ..registerFactory<CodeBatchCubit>(() => CodeBatchCubit(repo))
    ..registerFactory<GenerateCodesCubit>(
      () => GenerateCodesCubit(repo, builder),
    );
}

Future<void> unregisterCodesFakes() async {
  if (getIt.isRegistered<CodeBatchesCubit>()) {
    await getIt.unregister<CodeBatchesCubit>();
  }
  if (getIt.isRegistered<CodeBatchCubit>()) {
    await getIt.unregister<CodeBatchCubit>();
  }
  if (getIt.isRegistered<GenerateCodesCubit>()) {
    await getIt.unregister<GenerateCodesCubit>();
  }
}
