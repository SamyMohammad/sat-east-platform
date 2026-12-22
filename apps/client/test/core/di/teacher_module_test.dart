import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/di/teacher_module.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/review/domain/usecases/review_actions.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/activation_codes_repository.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/coupons_repository.dart';
import 'package:sat_east_client/features/teacher/sales/domain/repositories/sales_repository.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/assistants_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupon_form_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/coupons_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/course_prices_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/cubit/upload_video_cubit.dart';

import '../../features/teacher/review/review_fixtures.dart';

void main() {
  group('registerTeacher', () {
    late GetIt locator;
    setUp(() {
      locator = GetIt.asNewInstance()
        // Registered by configureDependencies in the app (the sales repository
        // sends the decision emails through it).
        ..registerLazySingleton<PaymentNotifyRemoteDataSource>(
          () => PaymentNotifyRemoteDataSource((_, _) async => null),
        );
    });
    tearDown(() => locator.reset());

    test('P5: registers the teacher area', () {
      registerTeacher(locator);
      expect(locator.isRegistered<CourseBuilderCubit>(), isTrue);
      expect(locator.isRegistered<ReviewCountsCubit>(), isTrue);
      expect(locator.isRegistered<UploadVideoCubit>(), isTrue);
    });

    test('GRD-04: registers the regrade cubit as a factory', () {
      registerTeacher(locator);
      expect(locator.isRegistered<QuestionRegradeCubit>(), isTrue);
      expect(
        locator<QuestionRegradeCubit>(),
        isNot(same(locator<QuestionRegradeCubit>())),
      );
    });

    test('ADM-05: registers the prices and assistants cubits', () {
      registerTeacher(locator);
      expect(locator.isRegistered<SalesRepository>(), isTrue);
      expect(locator.isRegistered<CoursePricesCubit>(), isTrue);
      expect(locator.isRegistered<TransferDetailsCubit>(), isTrue);
      expect(locator.isRegistered<AssistantsCubit>(), isTrue);
    });

    test('PAY-05: registers the coupon repository and cubits', () {
      registerTeacher(locator);
      expect(locator.isRegistered<CouponsRepository>(), isTrue);
      expect(locator.isRegistered<CouponsCubit>(), isTrue);
      expect(locator.isRegistered<CouponFormCubit>(), isTrue);
      expect(locator<CouponsCubit>(), isNot(same(locator<CouponsCubit>())));
      expect(
        locator<CouponFormCubit>(),
        isNot(same(locator<CouponFormCubit>())),
      );
    });

    test('PAY-06: registers the activation code repository and cubits', () {
      registerTeacher(locator);
      expect(locator.isRegistered<ActivationCodesRepository>(), isTrue);
      expect(locator.isRegistered<CodeBatchesCubit>(), isTrue);
      expect(locator.isRegistered<CodeBatchCubit>(), isTrue);
      expect(locator.isRegistered<GenerateCodesCubit>(), isTrue);
      expect(
        locator<GenerateCodesCubit>(),
        isNot(same(locator<GenerateCodesCubit>())),
      );
      expect(
        locator<CodeBatchesCubit>(),
        isNot(same(locator<CodeBatchesCubit>())),
      );
    });

    test('ADM-05: each cubit is a new instance', () {
      registerTeacher(locator);
      expect(
        locator<CoursePricesCubit>(),
        isNot(same(locator<CoursePricesCubit>())),
      );
      expect(
        locator<AssistantsCubit>(),
        isNot(same(locator<AssistantsCubit>())),
      );
    });

    test('P5: a second call is a no-op', () {
      registerTeacher(locator);
      expect(() => registerTeacher(locator), returnsNormally);
      expect(locator.isRegistered<CourseBuilderCubit>(), isTrue);
    });

    test('P5: pre-registered fakes are kept', () {
      final fake = ReviewCountsCubit(ReviewActions(FakeReviewRepository()));
      addTearDown(fake.close);
      locator.registerSingleton<ReviewCountsCubit>(fake);
      expect(() => registerTeacher(locator), returnsNormally);
      expect(locator<ReviewCountsCubit>(), same(fake));
      expect(locator.isRegistered<CourseBuilderCubit>(), isFalse);
    });
  });

  group('ensureTeacher', () {
    tearDown(getIt.reset);

    test('P5: loads and registers the teacher area once', () async {
      await ensureTeacher();
      expect(getIt.isRegistered<CourseBuilderCubit>(), isTrue);
      await expectLater(ensureTeacher(), completes);
      expect(getIt.isRegistered<ReviewCountsCubit>(), isTrue);
    });
  });
}
