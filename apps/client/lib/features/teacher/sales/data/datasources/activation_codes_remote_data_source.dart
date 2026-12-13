import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_rpc.dart';
import 'package:sat_east_client/features/teacher/sales/data/models/code_batch_model.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';

/// Activation code batch RPCs (PAY-06). Maps boundary exceptions to an
/// [AppError]. Neither the parameters nor the payloads are logged: they can
/// hold codes (S4-9).
class ActivationCodesRemoteDataSource {
  ActivationCodesRemoteDataSource(this._rpc);

  final RpcCaller _rpc;

  Future<Result<CodeBatchesPage>> listBatches(int page) => callSalesRpc(
    _rpc,
    'teacher_list_code_batches',
    {'p_page': page},
    codeBatchesPageFromJson,
  );

  Future<Result<CodeBatchDetail>> getBatch(String id) => callSalesRpc(
    _rpc,
    'teacher_get_code_batch',
    {'p_batch_id': id},
    codeBatchDetailFromJson,
  );

  Future<Result<String>> generate({
    required String courseId,
    required int count,
    required String label,
  }) => callSalesRpc(
    _rpc,
    'teacher_generate_activation_codes',
    {'p_course_id': courseId, 'p_count': count, 'p_note': label},
    _batchId,
  );
}

String _batchId(Object? json) {
  if (json case {'ok': true, 'batch_id': final String id} when id.isNotEmpty) {
    return id;
  }
  throw const FormatException('teacher_generate_activation_codes: bad payload');
}
