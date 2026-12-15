import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_state.dart';
import 'package:sat_east_client/features/teacher/settings/domain/entities/setting_spec.dart';

import '../../settings/settings_fixtures.dart';
import '../sales_fixtures.dart';

void main() {
  final decided = DateTime.utc(2026, 12, 9, 12);
  late FakeTeacherSettingsRepository settings;
  late DateTime clock;
  late RefundWindowCubit cubit;

  setUp(() {
    settings = FakeTeacherSettingsRepository();
    clock = decided.add(const Duration(hours: 1));
    cubit = RefundWindowCubit(settings, now: () => clock);
  });
  tearDown(() => cubit.close());

  test('PAY-11: starts unknown, so no order is refundable', () {
    expect(cubit.state, const RefundWindowUnknown());
    expect(cubit.isOpen(decided), isFalse);
  });

  test('PAY-11: load reads refund_window_hours', () async {
    settings.loadResult = Success(refundWindowSpecs(hours: 48));
    await cubit.load();
    expect(cubit.state, const RefundWindowKnown(48));
  });

  test('PAY-11: isOpen is true inside the window', () async {
    settings.loadResult = Success(refundWindowSpecs());
    await cubit.load();
    clock = decided.add(const Duration(hours: 23, minutes: 59));
    expect(cubit.isOpen(decided), isTrue);
  });

  test('PAY-11: isOpen is false exactly at and after the end', () async {
    settings.loadResult = Success(refundWindowSpecs());
    await cubit.load();
    clock = decided.add(const Duration(hours: 24));
    expect(cubit.isOpen(decided), isFalse);
    clock = decided.add(const Duration(hours: 25));
    expect(cubit.isOpen(decided), isFalse);
  });

  test('PAY-11: a zero-hour window is never open', () async {
    settings.loadResult = Success(refundWindowSpecs(hours: 0));
    await cubit.load();
    expect(cubit.isOpen(decided), isFalse);
  });

  test('PAY-11: a failed load stays unknown', () async {
    settings.loadResult = const Failure(AppError(ErrorCodes.forbidden));
    await cubit.load();
    expect(cubit.state, const RefundWindowUnknown());
    expect(cubit.isOpen(decided), isFalse);
  });

  test('PAY-11: settings without the key stay unknown', () async {
    settings.loadResult = Success(<SettingSpec>[...settingsSpecs]);
    await cubit.load();
    expect(cubit.state, const RefundWindowUnknown());
  });

  test('PAY-11: a result arriving after close emits nothing', () async {
    final gate = Completer<Result<List<SettingSpec>>>();
    settings.pendingLoad = gate.future;
    final run = cubit.load();
    await cubit.close();
    gate.complete(Success(refundWindowSpecs()));
    await run;
    expect(cubit.isClosed, isTrue);
  });
}
