import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/find_free_topic.dart';

/// The course whose free topic to offer on the no-course card; null until
/// found, and when there is none or the lookup failed (the offer is optional).
class FreeTopicCubit extends Cubit<String?> {
  FreeTopicCubit(this._find) : super(null);

  final FindFreeTopic _find;

  Future<void> load() async {
    final result = await _find();
    if (isClosed) return;
    emit(switch (result) {
      Success(:final value) => value,
      Failure() => null,
    });
  }
}
