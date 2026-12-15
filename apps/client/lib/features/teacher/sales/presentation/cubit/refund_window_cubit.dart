import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_state.dart';
import 'package:sat_east_client/features/teacher/settings/domain/repositories/teacher_settings_repository.dart';

/// Loads the `refund_window_hours` setting once so the detail can hide the
/// Refund button after the window. Teacher only (the settings RPC is
/// teacher-only). The server re-checks the window on every refund.
class RefundWindowCubit extends Cubit<RefundWindowState> {
  RefundWindowCubit(this._settings, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(const RefundWindowUnknown());

  static const settingKey = 'refund_window_hours';

  final TeacherSettingsRepository _settings;
  final DateTime Function() _now;

  Future<void> load() async {
    if (isClosed) return;
    final result = await _settings.load();
    if (isClosed) return;
    switch (result) {
      case Success(:final value):
        final hours = value
            .where((spec) => spec.key == settingKey)
            .firstOrNull
            ?.value;
        emit(
          hours == null
              ? const RefundWindowUnknown()
              : RefundWindowKnown(hours),
        );
      case Failure():
        emit(const RefundWindowUnknown());
    }
  }

  /// True while [decidedAt] plus the window is still ahead of now. False when
  /// the window is unknown.
  bool isOpen(DateTime decidedAt) {
    final current = state;
    if (current is! RefundWindowKnown) return false;
    return _now().isBefore(decidedAt.add(Duration(hours: current.hours)));
  }
}
