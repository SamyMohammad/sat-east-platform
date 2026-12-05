import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/di/teacher_module.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/review/domain/usecases/review_actions.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/cubit/upload_video_cubit.dart';

import '../../features/teacher/review/review_fixtures.dart';

void main() {
  group('registerTeacher', () {
    late GetIt locator;
    setUp(() => locator = GetIt.asNewInstance());
    tearDown(() => locator.reset());

    test('P5: registers the teacher area', () {
      registerTeacher(locator);
      expect(locator.isRegistered<CourseBuilderCubit>(), isTrue);
      expect(locator.isRegistered<ReviewCountsCubit>(), isTrue);
      expect(locator.isRegistered<UploadVideoCubit>(), isTrue);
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
