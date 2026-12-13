import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/di/mock_module.dart';
import 'package:sat_east_client/features/mock/domain/repositories/mock_repository.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_hub_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';

import '../router/fake_mock_hub_cubit.dart';

void main() {
  group('registerMock', () {
    late GetIt locator;
    setUp(() => locator = GetIt.asNewInstance());
    tearDown(() => locator.reset());

    test('P5: registers the mock hub', () {
      registerMock(locator);
      expect(locator.isRegistered<MockHubCubit>(), isTrue);
      expect(locator.isRegistered<MockExamCubit>(), isTrue);
      expect(locator.isRegistered<MockReportCubit>(), isTrue);
      expect(locator.isRegistered<MockRepository>(), isTrue);
    });

    test('P5: a second call is a no-op', () {
      registerMock(locator);
      expect(() => registerMock(locator), returnsNormally);
      expect(locator.isRegistered<MockHubCubit>(), isTrue);
    });
  });

  group('ensureMock', () {
    tearDown(getIt.reset);

    test('P5: loads and registers the mock hub once', () async {
      await ensureMock();
      expect(getIt.isRegistered<MockRepository>(), isTrue);
      await expectLater(ensureMock(), completes);
      expect(getIt.isRegistered<MockHubCubit>(), isTrue);
    });

    test('P5: a pre-registered fake hub cubit is kept', () async {
      registerFakeMockHubCubit();
      await ensureMock();
      expect(getIt.isRegistered<MockRepository>(), isFalse);
    });
  });
}
