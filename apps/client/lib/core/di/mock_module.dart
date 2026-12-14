import 'package:get_it/get_it.dart';
import 'package:sat_east_client/core/attempts/pending_answers.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/core/time/ticker.dart';
import 'package:sat_east_client/features/attempt_review/domain/repositories/attempt_review_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/mock/data/datasources/mock_remote_data_source.dart';
import 'package:sat_east_client/features/mock/data/repositories/mock_repository_impl.dart';
import 'package:sat_east_client/features/mock/domain/repositories/mock_repository.dart';
import 'package:sat_east_client/features/mock/domain/usecases/load_mock_report.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_hub_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_report_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Student mock hub registrations (ADR-011). Loaded only through
/// `ensureMock()` in `injection.dart`, so none of these types reach
/// `main.dart.js`.
///
/// Idempotent: returns early when [MockHubCubit] is already registered
/// (by an earlier call, or by fakes in tests).
void registerMock(GetIt getIt) {
  if (getIt.isRegistered<MockHubCubit>()) return;
  getIt
    ..registerLazySingleton<MockRemoteDataSource>(
      () => MockRemoteDataSource(
        getIt<RpcCaller>(),
        readResult: supabaseMockResultReader(getIt<SupabaseClient>()),
        readAttempts: supabaseMockAttemptsReader(getIt<SupabaseClient>()),
      ),
    )
    ..registerLazySingleton<MockRepository>(
      () => MockRepositoryImpl(
        getIt<MockRemoteDataSource>(),
        listEnrollments: getIt<AuthRepository>().listMyEnrollments,
      ),
    )
    ..registerLazySingleton<LoadMockReport>(
      () => LoadMockReport(
        getIt<MockRepository>(),
        getIt<AttemptReviewRepository>(),
      ),
    )
    ..registerFactory<MockHubCubit>(() => MockHubCubit(getIt<MockRepository>()))
    ..registerFactoryParam<MockExamCubit, String, void>(
      (groupId, _) => MockExamCubit(
        getIt<MockRepository>(),
        DateTime.now,
        defaultTicker,
        getIt<PendingAnswers>(),
        groupId,
      ),
    )
    ..registerFactoryParam<MockReportCubit, String, void>(
      (groupId, _) => MockReportCubit(getIt<LoadMockReport>(), groupId),
    );
}
