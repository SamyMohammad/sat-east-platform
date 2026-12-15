import 'package:equatable/equatable.dart';

sealed class RefundWindowState extends Equatable {
  const RefundWindowState();

  @override
  List<Object?> get props => [];
}

/// Not loaded yet, or the setting could not be read. No Refund button shows;
/// the server still enforces the window.
final class RefundWindowUnknown extends RefundWindowState {
  const RefundWindowUnknown();
}

final class RefundWindowKnown extends RefundWindowState {
  const RefundWindowKnown(this.hours);

  /// The `refund_window_hours` setting.
  final int hours;

  @override
  List<Object?> get props => [hours];
}
