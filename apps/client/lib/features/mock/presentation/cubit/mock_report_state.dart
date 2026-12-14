import 'package:equatable/equatable.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';

sealed class MockReportState extends Equatable {
  const MockReportState();

  @override
  List<Object?> get props => const [];
}

final class MockReportLoading extends MockReportState {
  const MockReportLoading();
}

final class MockReportLoaded extends MockReportState {
  const MockReportLoaded(this.report);

  final MockReport report;

  @override
  List<Object?> get props => [report];
}

final class MockReportFailed extends MockReportState {
  const MockReportFailed(this.error);

  final AppError error;

  @override
  List<Object?> get props => [error];
}
