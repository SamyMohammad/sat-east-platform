@Tags(['golden'])
library;

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/screens/course_builder_screen.dart';
import 'package:sat_east_client/features/teacher/mock/domain/usecases/find_sat_course.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_form_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_overview_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/screens/mock_form_screen.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/screens/mock_overview_screen.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_bank_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/screens/question_bank_screen.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/screens/question_editor_screen.dart';
import 'package:sat_east_client/features/teacher/review/presentation/screens/review_queue_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/screens/sales_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/code_batch_view.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/codes_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupons_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/prices_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/requests_tab.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/delete_student_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/teacher_settings_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/screens/teacher_settings_screen.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_shell.dart';

import '../../../features/teacher/course_builder/builder_fixtures.dart';
import '../../../features/teacher/mock/mock_fakes.dart';
import '../../../features/teacher/questions/bank_fixtures.dart';
import '../../../features/teacher/questions/editor_fixtures.dart';
import '../../../features/teacher/review/review_fixtures.dart';
import '../../../features/teacher/sales/codes_fixtures.dart' as codes;
import '../../../features/teacher/sales/coupons_fixtures.dart';
import '../../../features/teacher/sales/sales_fixtures.dart';
import '../../../features/teacher/settings/settings_fixtures.dart';
import '../feature_golden_harness.dart';

void main() {
  setUp(() {
    registerReviewFakes(
      repository: FakeReviewRepository()..reportsValue = openReports,
    );
    registerSalesFakes(
      repository: FakeSalesRepository()
        ..pages['under_review'] = {
          1: pageOf([
            request(),
            request(
              id: 'o2',
              extra: {'student_name': 'Omar Hany', 'payment_method': 'wallet'},
            ),
          ]),
        }
        ..prices = [
          coursePrice(),
          coursePrice(
            id: 'c2',
            title: 'EST Math',
            published: false,
            amount: null,
          ),
        ]
        ..transfer = sampleTransfer,
    );
    registerCouponsFakes(
      repository: FakeCouponsRepository()
        ..coupons = [
          coupon(),
          coupon(
            id: 'cp2',
            code: 'OFF200',
            extra: {
              'course_id': null,
              'course_title': null,
              'percent_off': null,
              'amount_off_minor': 20000,
              'max_uses': null,
              'used_count': 0,
              'expires_at': null,
              'active': false,
              'status': 'inactive',
            },
          ),
        ],
    );
    codes.registerCodesFakes(
      repository: codes.FakeActivationCodesRepository()
        ..firstPage = codes.pageOf(
          rows: [
            codes.batchJson(),
            codes.batchJson(
              id: 'b2',
              extra: {'note': null, 'redeemed_count': 0, 'code_count': 3},
            ),
          ],
          total: 2,
        ),
    );
  });
  tearDown(() async {
    await unregisterReviewFakes();
    await unregisterSalesFakes();
    await unregisterCouponsFakes();
    await codes.unregisterCodesFakes();
  });
  for (final brightness in Brightness.values) {
    for (final surface in [
      'builder',
      'review',
      'settings',
      'bank',
      'editor',
      'mock',
      'mockform',
      'sales_requests',
      'sales_prices',
      'sales_coupons',
      'sales_codes',
      'sales_codebatch',
    ]) {
      final widths =
          surface == 'builder' ||
              surface == 'bank' ||
              surface == 'mock' ||
              surface == 'mockform' ||
              surface.startsWith('sales_')
          ? [360.0, 1280.0]
          : [1280.0];
      for (final width in widths) {
        final name = 'teacher_${surface}_${brightness.name}_${width.toInt()}';
        testWidgets('ADM-01: golden $name', (tester) async {
          late final Widget body;
          late final String location;
          switch (surface) {
            case 'builder':
              final cubit = CourseBuilderCubit(FakeBuilderRepository());
              addTearDown(cubit.close);
              await cubit.load('c1');
              body = BlocProvider.value(
                value: cubit,
                child: const CourseBuilderView(courseId: 'c1'),
              );
              location = '/teacher/courses/c1';
            case 'review':
              body = const ReviewQueueScreen();
              location = '/teacher/review';
            case 'settings':
              final cubit = TeacherSettingsCubit(
                FakeTeacherSettingsRepository(),
              );
              addTearDown(cubit.close);
              await cubit.load();
              cubit.edit('pass_mark', 80);
              final deleteCubit = DeleteStudentCubit(
                FakeTeacherSettingsRepository(),
              );
              addTearDown(deleteCubit.close);
              body = MultiBlocProvider(
                providers: [
                  BlocProvider.value(value: cubit),
                  BlocProvider.value(value: deleteCubit),
                ],
                child: const TeacherSettingsView(),
              );
              location = '/teacher/settings';
            case 'bank':
              final cubit = QuestionBankCubit(
                FakeBankRepository(),
                schedule: FakeBankScheduler().schedule,
              );
              addTearDown(cubit.close);
              await cubit.load();
              body = BlocProvider.value(
                value: cubit,
                child: const QuestionBankView(),
              );
              location = '/teacher/questions';
            case 'editor':
              getIt.registerFactory<QuestionEditorCubit>(
                () => QuestionEditorCubit(
                  FakeEditorRepository(),
                  FakeBankRepository(),
                ),
              );
              addTearDown(() => getIt.unregister<QuestionEditorCubit>());
              getIt.registerFactory<QuestionRegradeCubit>(
                () => QuestionRegradeCubit(FakeEditorRepository()),
              );
              addTearDown(() => getIt.unregister<QuestionRegradeCubit>());
              body = const QuestionEditorScreen(questionId: 'q1');
              location = '/teacher/questions/q1';
            case 'mock':
              final cubit = MockOverviewCubit(
                FakeTeacherMockRepository()
                  ..overviewResult = Success(shortOverview),
                FindSatCourse(FakeBuilderRepository()),
              );
              addTearDown(cubit.close);
              await cubit.load();
              body = BlocProvider.value(
                value: cubit,
                child: const MockOverviewView(),
              );
              location = '/teacher/mock-exams';
            case 'mockform':
              final cubit = MockFormCubit(
                FakeTeacherMockRepository(),
                FakeEditorRepository(),
                FindSatCourse(FakeBuilderRepository()),
                setNo: 1,
                formNo: 2,
              );
              addTearDown(cubit.close);
              await cubit.load();
              body = BlocProvider.value(
                value: cubit,
                child: const MockFormView(),
              );
              location = '/teacher/mock-exams/1/2';
            case 'sales_requests':
              body = SalesScreen(child: RequestsTab.fromRoute(query: const {}));
              location = '/teacher/sales/requests';
            case 'sales_prices':
              body = const SalesScreen(child: PricesTab());
              location = '/teacher/sales/prices';
            case 'sales_coupons':
              body = const SalesScreen(child: CouponsTab());
              location = '/teacher/sales/coupons';
            case 'sales_codes':
              body = const SalesScreen(child: CodesTab());
              location = '/teacher/sales/codes';
            case 'sales_codebatch':
              body = const SalesScreen(child: CodeBatchView(batchId: 'b1'));
              location = '/teacher/sales/codes/b1';
          }
          await expectFeatureGolden(
            tester,
            name: '../../baselines/$name',
            width: width,
            height: 1000,
            brightness: brightness,
            location: location,
            child: TeacherShell(
              purchaseEnabled: surface.startsWith('sales'),
              child: body,
            ),
          );
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
        });
      }
    }
  }
}
