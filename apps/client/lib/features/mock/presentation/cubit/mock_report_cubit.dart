import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/mock/domain/usecases/load_mock_report.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_state.dart';

/// The skills and questions below the score of a finished mock. Separate from
/// `MockExamCubit` so a failed load never hides the score.
class MockReportCubit extends Cubit<MockReportState> {
  MockReportCubit(this._loadReport, this._groupId)
    : super(const MockReportLoading());

  final LoadMockReport _loadReport;
  final String _groupId;
  int _generation = 0;

  /// Loads the report; also the retry action.
  Future<void> load() async {
    if (isClosed) return;
    final generation = ++_generation;
    emit(const MockReportLoading());
    final result = await _loadReport(_groupId);
    if (isClosed || generation != _generation) return;
    emit(switch (result) {
      Success(:final value) => MockReportLoaded(value),
      Failure(:final error) => MockReportFailed(error),
    });
  }
}
