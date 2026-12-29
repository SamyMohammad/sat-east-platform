import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get_it/get_it.dart';
import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/core/analytics/analytics_service.dart';
import 'package:sat_east_client/core/attempts/data/hive_pending_answers.dart';
import 'package:sat_east_client/core/attempts/pending_answers.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/captcha/turnstile_captcha.dart';
import 'package:sat_east_client/core/di/mock_module.dart'
    deferred as mock_module;
import 'package:sat_east_client/core/di/teacher_module.dart'
    deferred as teacher_module;
import 'package:sat_east_client/core/env/env.dart';
import 'package:sat_east_client/core/files/file_picker.dart';
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/links/external_link_launcher.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/core/secure_screen/data/capture_event_remote_data_source.dart';
import 'package:sat_east_client/core/secure_screen/data/capture_event_repository_impl.dart';
import 'package:sat_east_client/core/secure_screen/data/secure_screen_factory.dart';
import 'package:sat_east_client/core/secure_screen/domain/capture_event_repository.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/core/theme/theme_mode_cubit.dart';
import 'package:sat_east_client/core/theme/theme_mode_store.dart';
import 'package:sat_east_client/core/time/ticker.dart';
import 'package:sat_east_client/core/window/exit_guard.dart';
import 'package:sat_east_client/core/window/windows_window.dart';
import 'package:sat_east_client/features/activation/data/datasources/activation_remote_data_source.dart';
import 'package:sat_east_client/features/activation/data/repositories/activation_repository_impl.dart';
import 'package:sat_east_client/features/activation/domain/repositories/activation_repository.dart';
import 'package:sat_east_client/features/activation/presentation/cubit/activation_cubit.dart';
import 'package:sat_east_client/features/attempt_review/data/datasources/attempt_review_remote_data_source.dart';
import 'package:sat_east_client/features/attempt_review/data/repositories/attempt_review_repository_impl.dart';
import 'package:sat_east_client/features/attempt_review/domain/repositories/attempt_review_repository.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_cubit.dart';
import 'package:sat_east_client/features/auth/data/datasources/account_deletion_remote_data_source.dart';
import 'package:sat_east_client/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_id_store.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_info.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_remote_data_source.dart';
import 'package:sat_east_client/features/auth/data/repositories/account_deletion_repository_impl.dart';
import 'package:sat_east_client/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:sat_east_client/features/auth/data/repositories/device_repository_impl.dart';
import 'package:sat_east_client/features/auth/domain/repositories/account_deletion_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/device_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_deletion_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/catalogue/data/datasources/catalogue_remote_data_source.dart';
import 'package:sat_east_client/features/catalogue/data/repositories/catalogue_repository_impl.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/find_free_topic.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/free_topic_cubit.dart';
import 'package:sat_east_client/features/course_map/data/datasources/course_map_remote_data_source.dart';
import 'package:sat_east_client/features/course_map/data/repositories/course_map_repository_impl.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/course_map/domain/usecases/get_course_map_overview.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/home/data/datasources/home_mock_remote_data_source.dart';
import 'package:sat_east_client/features/home/data/datasources/home_settings_remote_data_source.dart';
import 'package:sat_east_client/features/home/data/repositories/home_mock_repository_impl.dart';
import 'package:sat_east_client/features/home/data/repositories/home_settings_repository_impl.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_mock_repository.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_settings_repository.dart';
import 'package:sat_east_client/features/home/domain/usecases/get_home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/homework/data/datasources/homework_remote_data_source.dart';
import 'package:sat_east_client/features/homework/data/repositories/homework_repository_impl.dart';
import 'package:sat_east_client/features/homework/domain/repositories/homework_repository.dart';
import 'package:sat_east_client/features/homework/presentation/cubit/homework_cubit.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/data/repositories/notes_repository_impl.dart';
import 'package:sat_east_client/features/notes/domain/repositories/notes_repository.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_cubit.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
import 'package:sat_east_client/features/payments/data/datasources/payments_remote_data_source.dart';
import 'package:sat_east_client/features/payments/data/repositories/payments_repository_impl.dart';
import 'package:sat_east_client/features/payments/domain/repositories/payments_repository.dart';
import 'package:sat_east_client/features/payments/domain/usecases/get_course_purchase_status.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/checkout_cubit.dart';
import 'package:sat_east_client/features/payments/presentation/cubit/orders_cubit.dart';
import 'package:sat_east_client/features/practice/data/datasources/practice_remote_data_source.dart';
import 'package:sat_east_client/features/practice/data/repositories/practice_repository_impl.dart';
import 'package:sat_east_client/features/practice/domain/repositories/practice_repository.dart';
import 'package:sat_east_client/features/practice/presentation/cubit/practice_cubit.dart';
import 'package:sat_east_client/features/quiz/data/datasources/quiz_remote_data_source.dart';
import 'package:sat_east_client/features/quiz/data/repositories/quiz_repository_impl.dart';
import 'package:sat_east_client/features/quiz/domain/repositories/quiz_repository.dart';
import 'package:sat_east_client/features/quiz/presentation/cubit/quiz_cubit.dart';
import 'package:sat_east_client/features/skills/data/datasources/skills_remote_data_source.dart';
import 'package:sat_east_client/features/skills/data/repositories/skills_repository_impl.dart';
import 'package:sat_east_client/features/skills/domain/repositories/skills_repository.dart';
import 'package:sat_east_client/features/skills/presentation/cubit/skills_cubit.dart';
import 'package:sat_east_client/features/topic/data/datasources/topic_remote_data_source.dart';
import 'package:sat_east_client/features/topic/data/repositories/topic_repository_impl.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_cubit.dart';
import 'package:sat_east_client/features/video/data/datasources/video_remote_data_source.dart';
import 'package:sat_east_client/features/video/data/repositories/hive_player_preferences.dart';
import 'package:sat_east_client/features/video/data/repositories/video_repository_impl.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_factory.dart';
import 'package:sat_east_client/features/video/domain/repositories/player_preferences.dart';
import 'package:sat_east_client/features/video/domain/repositories/video_repository.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_lesson_cubit.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final GetIt getIt = GetIt.instance;

/// Calls `<function>/<path>` through the signed-in client.
EdgeCaller _edgeCaller(String function) =>
    (path, body) async => (await getIt<SupabaseClient>().functions.invoke(
      '$function/$path',
      body: body,
    )).data;

/// Registers services and repositories as lazy singletons, cubits as
/// factories (ADR-007 §2). Features add their own `register*` calls here.
///
/// [errorReporter] and [analytics] are built in `main.dart` because they must
/// exist before the app starts (ADR-008). [deviceBox] is the opened Hive box
/// that persists the device id. The notes cache boxes are null when they could
/// not be opened; notes then always download.
void configureDependencies({
  required ErrorReporter errorReporter,
  required AnalyticsService analytics,
  required Box<String> deviceBox,
  required Box<String> settingsBox,
  required Box<String> pendingAnswersBox,
  LazyBox<Uint8List>? notesPdfBox,
  Box<String>? notesPdfIndexBox,
}) {
  if (notesPdfBox != null && notesPdfIndexBox != null) {
    getIt.registerLazySingleton<NotesCache>(
      () => NotesCache(
        bytes: notesPdfBox,
        index: notesPdfIndexBox,
        readLimit: () => getIt<SupabaseClient>()
            .from('settings')
            .select('value')
            .eq('key', 'notes_cache_max_mb')
            .single(),
        reporter: getIt<ErrorReporter>(),
      ),
    );
  }
  getIt
    ..registerLazySingleton<SupabaseClient>(() => Supabase.instance.client)
    ..registerLazySingleton<RpcCaller>(
      () =>
          (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
    )
    ..registerLazySingleton<EdgeCaller>(
      () => _edgeCaller('api'),
      instanceName: edgeCallerInstanceName,
    )
    ..registerLazySingleton<EdgeCaller>(
      () => _edgeCaller('notes'),
      instanceName: notesEdgeCallerInstanceName,
    )
    ..registerLazySingleton<ExternalLinkLauncher>(() => launchExternalLink)
    ..registerLazySingleton<FilePickerService>(createFilePicker)
    ..registerLazySingleton<ExitGuard>(
      () => ExitGuard(
        restore: () => getIt<WindowsWindow>().restore(),
        onRestoreError: (error, stack) => unawaited(
          getIt<ErrorReporter>().captureError(
            error,
            stack,
            hint: 'Restore window',
          ),
        ),
      ),
    )
    ..registerLazySingleton<WindowsWindow>(WindowsWindow.new)
    ..registerLazySingleton<Captcha>(
      () => createCaptcha(
        Env.turnstileSiteKey,
        // Env.webAppUrl is a build-time define; its default only matches here.
        // ignore: avoid_redundant_argument_values
        webAppUrl: Env.webAppUrl,
        reporter: getIt<ErrorReporter>(),
        openLink: getIt<ExternalLinkLauncher>(),
      ),
    )
    ..registerSingleton<ErrorReporter>(errorReporter)
    ..registerSingleton<AnalyticsService>(analytics)
    ..registerLazySingleton<PendingAnswers>(
      () => HivePendingAnswers(
        pendingAnswersBox,
        reporter: getIt<ErrorReporter>(),
      ),
    )
    ..registerLazySingleton<ThemeModeStore>(
      () => ThemeModeStore(settingsBox, getIt<ErrorReporter>()),
    )
    // App-wide preference state, like the session cubit below.
    ..registerLazySingleton<ThemeModeCubit>(
      () => ThemeModeCubit(getIt<ThemeModeStore>())..load(),
      dispose: (cubit) => cubit.close(),
    )
    // Auth and device registration (P1).
    ..registerLazySingleton<DeviceIdStore>(() => DeviceIdStore(deviceBox))
    ..registerLazySingleton<DeviceInfo>(DeviceInfo.new)
    ..registerLazySingleton<AuthRemoteDataSource>(
      () => AuthRemoteDataSource(
        getIt<SupabaseClient>().auth,
        client: getIt<SupabaseClient>(),
      ),
    )
    ..registerLazySingleton<DeviceRemoteDataSource>(
      () => DeviceRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
        edge: getIt<EdgeCaller>(instanceName: edgeCallerInstanceName),
      ),
    )
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        getIt<AuthRemoteDataSource>(),
        clearDeviceData: () async {
          if (getIt.isRegistered<NotesCache>()) {
            await getIt<NotesCache>().clear();
          }
        },
      ),
    )
    ..registerLazySingleton<DeviceRepository>(
      () => DeviceRepositoryImpl(
        idStore: getIt<DeviceIdStore>(),
        info: getIt<DeviceInfo>(),
        remote: getIt<DeviceRemoteDataSource>(),
      ),
    )
    ..registerLazySingleton<AccountDeletionRemoteDataSource>(
      () => AccountDeletionRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<AccountDeletionRepository>(
      () => AccountDeletionRepositoryImpl(
        getIt<AccountDeletionRemoteDataSource>(),
      ),
    )
    ..registerLazySingleton<CourseMapRemoteDataSource>(
      () => CourseMapRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<CourseMapRepository>(
      () => CourseMapRepositoryImpl(getIt<CourseMapRemoteDataSource>()),
    )
    ..registerLazySingleton<PracticeRemoteDataSource>(
      () => PracticeRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<PracticeRepository>(
      () => PracticeRepositoryImpl(getIt<PracticeRemoteDataSource>()),
    )
    ..registerFactory<PracticeCubit>(
      () => PracticeCubit(getIt<PracticeRepository>(), DateTime.now),
    )
    ..registerLazySingleton<GetCourseMapOverview>(
      () => GetCourseMapOverview(
        getIt<CourseMapRepository>(),
        getIt<TopicRepository>(),
      ),
    )
    ..registerFactory<CourseMapCubit>(
      () => CourseMapCubit(getIt<GetCourseMapOverview>()),
    )
    ..registerLazySingleton<SkillsRemoteDataSource>(
      () => SkillsRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<SkillsRepository>(
      () => SkillsRepositoryImpl(getIt<SkillsRemoteDataSource>()),
    )
    ..registerFactory<SkillsCubit>(
      () =>
          SkillsCubit(getIt<SkillsRepository>(), getIt<CourseMapRepository>()),
    )
    ..registerLazySingleton<QuizRemoteDataSource>(
      () => QuizRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<QuizRepository>(
      () => QuizRepositoryImpl(getIt<QuizRemoteDataSource>()),
    )
    ..registerFactory<QuizCubit>(
      () => QuizCubit(
        getIt<QuizRepository>(),
        DateTime.now,
        defaultTicker,
        getIt<PendingAnswers>(),
      ),
    )
    ..registerLazySingleton<HomeworkRemoteDataSource>(
      () => HomeworkRemoteDataSource(getIt<RpcCaller>()),
    )
    ..registerLazySingleton<HomeworkRepository>(
      () => HomeworkRepositoryImpl(getIt<HomeworkRemoteDataSource>()),
    )
    ..registerFactory<HomeworkCubit>(
      () => HomeworkCubit(
        getIt<HomeworkRepository>(),
        DateTime.now,
        defaultTicker,
        getIt<PendingAnswers>(),
      ),
    )
    ..registerLazySingleton<AttemptReviewRemoteDataSource>(
      () => AttemptReviewRemoteDataSource(getIt<RpcCaller>()),
    )
    ..registerLazySingleton<AttemptReviewRepository>(
      () => AttemptReviewRepositoryImpl(getIt<AttemptReviewRemoteDataSource>()),
    )
    ..registerFactory<AttemptReviewCubit>(
      () => AttemptReviewCubit(getIt<AttemptReviewRepository>()),
    )
    ..registerLazySingleton<TopicRemoteDataSource>(
      () => TopicRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<TopicRepository>(
      () => TopicRepositoryImpl(getIt<TopicRemoteDataSource>()),
    )
    ..registerLazySingleton<HomeSettingsRemoteDataSource>(
      () => HomeSettingsRemoteDataSource(
        readWarnDays: () => getIt<SupabaseClient>()
            .from('settings')
            .select('value')
            .eq('key', 'access_expiry_warn_days')
            .single(),
      ),
    )
    ..registerLazySingleton<HomeSettingsRepository>(
      () => HomeSettingsRepositoryImpl(getIt<HomeSettingsRemoteDataSource>()),
    )
    ..registerLazySingleton<HomeMockRemoteDataSource>(
      () => HomeMockRemoteDataSource(getIt<RpcCaller>()),
    )
    ..registerLazySingleton<HomeMockRepository>(
      () => HomeMockRepositoryImpl(getIt<HomeMockRemoteDataSource>()),
    )
    ..registerLazySingleton<GetHomeSummary>(
      () => GetHomeSummary(
        getIt<CourseMapRepository>(),
        getIt<TopicRepository>(),
        getIt<AuthRepository>(),
        getIt<HomeSettingsRepository>(),
        getIt<SkillsRepository>(),
        getIt<HomeMockRepository>(),
        DateTime.now,
      ),
    )
    ..registerFactory<HomeCubit>(() => HomeCubit(getIt<GetHomeSummary>()))
    ..registerFactory<TopicCubit>(() => TopicCubit(getIt<TopicRepository>()))
    // Ruled exception to "cubits are factories": AuthCubit is app-wide
    // session state that the router also reads, so it must be one instance.
    ..registerLazySingleton<AuthCubit>(
      () => AuthCubit(
        getIt<AuthRepository>(),
        getIt<DeviceRepository>(),
        getIt<ErrorReporter>(),
      ),
    )
    // Capture protection (SEC-03/05/06). Ruled exception to "cubits are
    // factories", like AuthCubit: it mirrors app-wide session state and every
    // protected screen must read the same instance.
    ..registerLazySingleton<SecureScreen>(createSecureScreen)
    ..registerLazySingleton<CaptureEventRepository>(
      () => CaptureEventRepositoryImpl(
        CaptureEventRemoteDataSource(
          getIt<RpcCaller>(),
          getIt<SecureScreen>().platform,
        ),
      ),
    )
    ..registerLazySingleton<SecureScreenCubit>(
      () => SecureScreenCubit(
        screen: getIt<SecureScreen>(),
        events: getIt<CaptureEventRepository>(),
        auth: getIt<AuthRepository>(),
        authChanges: getIt<AuthCubit>().stream,
        currentAuth: () => getIt<AuthCubit>().state,
        reporter: getIt<ErrorReporter>(),
      ),
    )
    ..registerFactory<AccountCubit>(
      () => AccountCubit(getIt<AuthRepository>(), getIt<DeviceRepository>()),
    )
    ..registerFactory<AccountDeletionCubit>(
      () => AccountDeletionCubit(getIt<AccountDeletionRepository>()),
    )
    ..registerLazySingleton<ActivationRemoteDataSource>(
      () => ActivationRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<ActivationRepository>(
      () => ActivationRepositoryImpl(getIt<ActivationRemoteDataSource>()),
    )
    ..registerFactory<ActivationCubit>(
      () => ActivationCubit(getIt<ActivationRepository>()),
    )
    ..registerLazySingleton<CatalogueRemoteDataSource>(
      () => CatalogueRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<CatalogueRepository>(
      () => CatalogueRepositoryImpl(getIt<CatalogueRemoteDataSource>()),
    )
    ..registerFactory<FreeTopicCubit>(
      () => FreeTopicCubit(
        FindFreeTopic(
          getIt<CatalogueRepository>(),
          getIt<CheckCoursePreview>(),
        ),
      ),
    )
    ..registerFactory<CatalogueCubit>(
      () => CatalogueCubit(getIt<CatalogueRepository>()),
    )
    ..registerLazySingleton(
      () => CheckCoursePreview(getIt<CourseMapRepository>()),
    )
    ..registerFactory<CoursePageCubit>(
      () => CoursePageCubit(
        getIt<CatalogueRepository>(),
        getIt<CheckCoursePreview>(),
        getIt<GetCoursePurchaseStatus>(),
      ),
    )
    ..registerFactory<VideoLessonCubit>(
      () => VideoLessonCubit(getIt<TopicRepository>()),
    )
    ..registerLazySingleton<PlayerPreferences>(
      () => HivePlayerPreferences(settingsBox, getIt<ErrorReporter>()),
    )
    ..registerFactory<VideoPlayerCubit>(
      () => VideoPlayerCubit(
        getIt<VideoRepository>(),
        createVideoEngine,
        periodic: Timer.periodic,
        now: DateTime.now,
        preferences: getIt<PlayerPreferences>(),
      ),
    )
    ..registerLazySingleton<VideoRemoteDataSource>(
      () => VideoRemoteDataSource(
        edge: getIt<EdgeCaller>(instanceName: edgeCallerInstanceName),
        rpc: getIt<RpcCaller>(),
        readSettings: () => getIt<SupabaseClient>()
            .from('settings')
            .select('key,value')
            .inFilter('key', [
              'video_progress_interval_s',
              'video_watermark_move_s',
            ]),
      ),
    )
    ..registerLazySingleton<VideoRepository>(
      () => VideoRepositoryImpl(getIt<VideoRemoteDataSource>()),
    )
    ..registerLazySingleton<NotesRemoteDataSource>(
      () => NotesRemoteDataSource(
        edge: getIt<EdgeCaller>(instanceName: notesEdgeCallerInstanceName),
        rpc: getIt<RpcCaller>(),
      ),
    )
    ..registerLazySingleton<NotesRepository>(
      () => NotesRepositoryImpl(
        getIt<NotesRemoteDataSource>(),
        cache: getIt.isRegistered<NotesCache>() ? getIt<NotesCache>() : null,
        userId: () => getIt<AuthRepository>().currentUser?.id,
        reporter: getIt<ErrorReporter>(),
      ),
    )
    ..registerFactory<NotesViewerCubit>(
      () => NotesViewerCubit(getIt<NotesRepository>()),
    )
    ..registerLazySingleton<PaymentsRemoteDataSource>(
      () => PaymentsRemoteDataSource(
        getIt<RpcCaller>(),
        (
          path,
          bytes,
          contentType,
        ) async {
          await getIt<SupabaseClient>().storage
              .from('payment-proofs')
              .uploadBinary(
                path,
                bytes,
                fileOptions: FileOptions(contentType: contentType),
              );
        },
        () => getIt<SupabaseClient>().auth.currentUser?.id,
        readRefundWindow: () => getIt<SupabaseClient>()
            .from('settings')
            .select('value')
            .eq('key', 'refund_window_hours')
            .single(),
      ),
    )
    ..registerLazySingleton<PaymentNotifyRemoteDataSource>(
      () => PaymentNotifyRemoteDataSource(
        getIt<EdgeCaller>(instanceName: edgeCallerInstanceName),
      ),
    )
    ..registerLazySingleton<PaymentsRepository>(
      () => PaymentsRepositoryImpl(
        getIt<PaymentsRemoteDataSource>(),
        getIt<PaymentNotifyRemoteDataSource>(),
      ),
    )
    ..registerLazySingleton(
      () => GetCoursePurchaseStatus(
        getIt<PaymentsRepository>(),
        getIt<AuthRepository>(),
      ),
    )
    ..registerFactory<CheckoutCubit>(
      () => CheckoutCubit(
        catalogue: getIt<CatalogueRepository>(),
        payments: getIt<PaymentsRepository>(),
        purchaseStatus: getIt<GetCoursePurchaseStatus>(),
        filePicker: getIt<FilePickerService>(),
        now: DateTime.now,
      ),
    )
    ..registerFactory<OrdersCubit>(
      () => OrdersCubit(payments: getIt<PaymentsRepository>()),
    );
}

/// Loads the teacher area's code and registers its dependencies (ADR-011).
/// Safe to call on every teacher route: registration is idempotent.
Future<void> ensureTeacher() async {
  await teacher_module.loadLibrary();
  teacher_module.registerTeacher(getIt);
}

/// Loads the student mock hub's code and registers its dependencies
/// (ADR-011). Safe to call on every mock route: registration is idempotent.
Future<void> ensureMock() async {
  await mock_module.loadLibrary();
  mock_module.registerMock(getIt);
}

/// Loads the deferred DI modules without registering anything. Widget tests
/// call it in `setUpAll`: a deferred load can't reliably complete inside the
/// tester's fake async zone.
@visibleForTesting
Future<void> preloadDeferredModules() async {
  await teacher_module.loadLibrary();
  await mock_module.loadLibrary();
}
