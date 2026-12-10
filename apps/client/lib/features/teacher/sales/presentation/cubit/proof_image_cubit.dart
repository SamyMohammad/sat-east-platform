import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_state.dart';

/// Loads the screenshot of one order's proof.
class ProofImageCubit extends Cubit<ProofImageState> {
  ProofImageCubit(this._repository) : super(const ProofImageLoading());

  final SalesRepository _repository;
  String? _path;

  Future<void> load(String path) async {
    _path = path;
    if (isClosed) return;
    emit(const ProofImageLoading());
    final result = await _repository.downloadProof(path);
    // The detail may have moved on to another proof meanwhile.
    if (isClosed || _path != path) return;
    switch (result) {
      case Success(:final value):
        emit(ProofImageLoaded(value));
      case Failure(:final error) when error.code == ErrorCodes.proofNotFound:
        emit(const ProofImageMissing());
      case Failure(:final error):
        emit(ProofImageError(error));
    }
  }

  Future<void> retry() async {
    final path = _path;
    if (path != null) await load(path);
  }
}
