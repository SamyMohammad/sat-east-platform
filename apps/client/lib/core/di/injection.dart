import 'dart:async';

import 'package:get_it/get_it.dart';
import 'package:hive_ce/hive.dart';
import 'package:http/http.dart' as http;
import 'package:sat_east_client/core/analytics/analytics_service.dart';
import 'package:sat_east_client/core/attempts/data/hive_pending_answers.dart';
import 'package:sat_east_client/core/attempts/pending_answers.dart';
import 'package:sat_east_client/core/captcha/captcha.dart';
import 'package:sat_east_client/core/captcha/turnstile_captcha.dart';
import 'package:sat_east_client/core/env/env.dart';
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
import 'package:sat_east_client/features/activation/data/datasources/activation_remote_data_source.dart';
import 'package:sat_east_client/features/activation/data/repositories/activation_repository_impl.dart';
import 'package:sat_east_client/features/activation/domain/repositories/activation_repository.dart';
import 'package:sat_east_client/features/activation/presentation/cubit/activation_cubit.dart';
import 'package:sat_east_client/features/attempt_review/data/datasources/attempt_review_remote_data_source.dart';
import 'package:sat_east_client/features/attempt_review/data/repositories/attempt_review_repository_impl.dart';
import 'package:sat_east_client/features/attempt_review/domain/repositories/attempt_review_repository.dart';
import 'package:sat_east_client/features/attempt_review/presentation/cubit/attempt_review_cubit.dart';
import 'package:sat_east_client/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_id_store.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_info.dart';
import 'package:sat_east_client/features/auth/data/datasources/device_remote_data_source.dart';
import 'package:sat_east_client/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:sat_east_client/features/auth/data/repositories/device_repository_impl.dart';
import 'package:sat_east_client/features/auth/domain/repositories/auth_repository.dart';
import 'package:sat_east_client/features/auth/domain/repositories/device_repository.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/account_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/catalogue/data/datasources/catalogue_remote_data_source.dart';
import 'package:sat_east_client/features/catalogue/data/repositories/catalogue_repository_impl.dart';
import 'package:sat_east_client/features/catalogue/domain/repositories/catalogue_repository.dart';
import 'package:sat_east_client/features/catalogue/domain/usecases/check_course_preview.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/catalogue_cubit.dart';
import 'package:sat_east_client/features/catalogue/presentation/cubit/course_page_cubit.dart';
import 'package:sat_east_client/features/course_map/data/datasources/course_map_remote_data_source.dart';
import 'package:sat_east_client/features/course_map/data/repositories/course_map_repository_impl.dart';
import 'package:sat_east_client/features/course_map/domain/repositories/course_map_repository.dart';
import 'package:sat_east_client/features/course_map/domain/usecases/get_course_map_overview.dart';
import 'package:sat_east_client/features/course_map/presentation/cubit/course_map_cubit.dart';
import 'package:sat_east_client/features/home/data/datasources/home_settings_remote_data_source.dart';
import 'package:sat_east_client/features/home/data/repositories/home_settings_repository_impl.dart';
import 'package:sat_east_client/features/home/domain/repositories/home_settings_repository.dart';
import 'package:sat_east_client/features/home/domain/usecases/get_home_summary.dart';
import 'package:sat_east_client/features/home/presentation/cubit/home_cubit.dart';
import 'package:sat_east_client/features/homework/data/datasources/homework_remote_data_source.dart';
import 'package:sat_east_client/features/homework/data/repositories/homework_repository_impl.dart';
import 'package:sat_east_client/features/homework/domain/repositories/homework_repository.dart';
import 'package:sat_east_client/features/homework/presentation/cubit/homework_cubit.dart';
import 'package:sat_east_client/features/mock/data/datasources/mock_remote_data_source.dart';
import 'package:sat_east_client/features/mock/data/repositories/mock_repository_impl.dart';
import 'package:sat_east_client/features/mock/domain/repositories/mock_repository.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_exam_cubit.dart';
import 'package:sat_east_client/features/mock/presentation/cubit/mock_hub_cubit.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/data/repositories/notes_repository_impl.dart';
import 'package:sat_east_client/features/notes/domain/repositories/notes_repository.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_cubit.dart';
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
import 'package:sat_east_client/features/teacher/course_builder/data/datasources/course_builder_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/course_builder/data/repositories/course_builder_repository_impl.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/repositories/course_builder_repository.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/data/datasources/teacher_mock_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/mock/data/repositories/teacher_mock_repository_impl.dart';
import 'package:sat_east_client/features/teacher/mock/domain/repositories/teacher_mock_repository.dart';
import 'package:sat_east_client/features/teacher/mock/domain/usecases/find_sat_course.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_form_cubit.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/cubit/mock_overview_cubit.dart';
import 'package:sat_east_client/features/teacher/notes/data/datasources/teacher_notes_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/notes/data/repositories/teacher_notes_repository_impl.dart';
import 'package:sat_east_client/features/teacher/notes/data/services/pdfrx_page_counter.dart';
import 'package:sat_east_client/features/teacher/notes/domain/repositories/teacher_notes_repository.dart';
import 'package:sat_east_client/features/teacher/notes/domain/services/pdf_page_counter.dart';
import 'package:sat_east_client/features/teacher/notes/domain/usecases/teacher_notes_actions.dart';
import 'package:sat_east_client/features/teacher/notes/presentation/cubit/teacher_notes_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/data/datasources/question_bank_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/questions/data/datasources/question_editor_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/questions/data/datasources/question_import_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/questions/data/repositories/question_bank_repository_impl.dart';
import 'package:sat_east_client/features/teacher/questions/data/repositories/question_editor_repository_impl.dart';
import 'package:sat_east_client/features/teacher/questions/data/repositories/question_import_repository_impl.dart';
import 'package:sat_east_client/features/teacher/questions/data/services/bank_timer_scheduler.dart';
import 'package:sat_east_client/features/teacher/questions/data/services/file_picker.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_bank_repository.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_editor_repository.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_import_repository.dart';
import 'package:sat_east_client/features/teacher/questions/domain/services/file_picker_service.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_bank_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_import_cubit.dart';
import 'package:sat_east_client/features/teacher/review/data/datasources/review_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/review/data/repositories/review_repository_impl.dart';
import 'package:sat_east_client/features/teacher/review/domain/repositories/review_repository.dart';
import 'package:sat_east_client/features/teacher/review/domain/usecases/review_actions.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_queue_cubit.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_reports_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/data/datasources/teacher_settings_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/settings/data/repositories/teacher_settings_repository_impl.dart';
import 'package:sat_east_client/features/teacher/settings/domain/repositories/teacher_settings_repository.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/delete_student_cubit.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/cubit/teacher_settings_cubit.dart';
import 'package:sat_east_client/features/teacher/videos/data/datasources/teacher_videos_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/videos/data/datasources/video_upload_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/videos/data/repositories/teacher_videos_repository_impl.dart';
import 'package:sat_east_client/features/teacher/videos/data/repositories/video_upload_repository_impl.dart';
import 'package:sat_east_client/features/teacher/videos/data/services/http_video_uploader.dart';
import 'package:sat_east_client/features/teacher/videos/data/services/video_picker.dart';
import 'package:sat_east_client/features/teacher/videos/data/services/video_transcoder.dart';
import 'package:sat_east_client/features/teacher/videos/domain/repositories/teacher_videos_repository.dart';
import 'package:sat_east_client/features/teacher/videos/domain/repositories/video_upload_repository.dart';
import 'package:sat_east_client/features/teacher/videos/domain/services/video_picker.dart';
import 'package:sat_east_client/features/teacher/videos/domain/usecases/publish_video.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/cubit/teacher_videos_cubit.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/cubit/upload_video_cubit.dart';
import 'package:sat_east_client/features/topic/data/datasources/topic_remote_data_source.dart';
import 'package:sat_east_client/features/topic/data/repositories/topic_repository_impl.dart';
import 'package:sat_east_client/features/topic/domain/repositories/topic_repository.dart';
import 'package:sat_east_client/features/topic/presentation/cubit/topic_cubit.dart';
import 'package:sat_east_client/features/video/data/datasources/video_remote_data_source.dart';
import 'package:sat_east_client/features/video/data/repositories/video_repository_impl.dart';
import 'package:sat_east_client/features/video/data/services/video_engine_factory.dart';
import 'package:sat_east_client/features/video/domain/repositories/video_repository.dart';
import 'package:sat_east_client/features/video/presentation/cubit/video_player_cubit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final GetIt getIt = GetIt.instance;

/// Registers services and repositories as lazy singletons, cubits as
/// factories (ADR-007 §2). Features add their own `register*` calls here.
///
/// [errorReporter] and [analytics] are built in `main.dart` because they must
/// exist before the app starts (ADR-008). [deviceBox] is the opened Hive box
/// that persists the device id.
void configureDependencies({
  required ErrorReporter errorReporter,
  required AnalyticsService analytics,
  required Box<String> deviceBox,
  required Box<String> settingsBox,
  required Box<String> pendingAnswersBox,
}) {
  getIt
    ..registerLazySingleton<SupabaseClient>(() => Supabase.instance.client)
    ..registerLazySingleton<RpcCaller>(
      () =>
          (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
    )
    ..registerLazySingleton<EdgeCaller>(
      () =>
          (path, body) async => (await getIt<SupabaseClient>().functions.invoke(
            'api/$path',
            body: body,
          )).data,
      instanceName: edgeCallerInstanceName,
    )
    ..registerLazySingleton<ExternalLinkLauncher>(() => launchExternalLink)
    ..registerLazySingleton<Captcha>(() => createCaptcha(Env.turnstileSiteKey))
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
      ),
    )
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(getIt<AuthRemoteDataSource>()),
    )
    ..registerLazySingleton<DeviceRepository>(
      () => DeviceRepositoryImpl(
        idStore: getIt<DeviceIdStore>(),
        info: getIt<DeviceInfo>(),
        remote: getIt<DeviceRemoteDataSource>(),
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
    ..registerLazySingleton<MockRemoteDataSource>(
      () => MockRemoteDataSource(
        getIt<RpcCaller>(),
        readResult: supabaseMockResultReader(getIt<SupabaseClient>()),
      ),
    )
    ..registerLazySingleton<MockRepository>(
      () => MockRepositoryImpl(
        getIt<MockRemoteDataSource>(),
        listEnrollments: getIt<AuthRepository>().listMyEnrollments,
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
    ..registerLazySingleton<GetHomeSummary>(
      () => GetHomeSummary(
        getIt<CourseMapRepository>(),
        getIt<TopicRepository>(),
        getIt<AuthRepository>(),
        getIt<HomeSettingsRepository>(),
        getIt<SkillsRepository>(),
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
      ),
    )
    ..registerLazySingleton<CourseBuilderRemoteDataSource>(
      () => CourseBuilderRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<CourseBuilderRepository>(
      () => CourseBuilderRepositoryImpl(getIt<CourseBuilderRemoteDataSource>()),
    )
    ..registerFactory<CourseBuilderCubit>(
      () => CourseBuilderCubit(getIt<CourseBuilderRepository>()),
    )
    ..registerLazySingleton<TeacherSettingsRemoteDataSource>(
      () => TeacherSettingsRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<TeacherSettingsRepository>(
      () => TeacherSettingsRepositoryImpl(
        getIt<TeacherSettingsRemoteDataSource>(),
      ),
    )
    ..registerFactory<TeacherSettingsCubit>(
      () => TeacherSettingsCubit(getIt<TeacherSettingsRepository>()),
    )
    ..registerFactory<DeleteStudentCubit>(
      () => DeleteStudentCubit(getIt<TeacherSettingsRepository>()),
    )
    ..registerLazySingleton<FilePickerService>(createFilePicker)
    ..registerLazySingleton<QuestionImportRemoteDataSource>(
      () => QuestionImportRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<QuestionImportRepository>(
      () =>
          QuestionImportRepositoryImpl(getIt<QuestionImportRemoteDataSource>()),
    )
    ..registerFactory<QuestionImportCubit>(
      () => QuestionImportCubit(
        getIt<QuestionImportRepository>(),
        getIt<FilePickerService>(),
      ),
    )
    ..registerLazySingleton<QuestionBankRemoteDataSource>(
      () => QuestionBankRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<QuestionBankRepository>(
      () => QuestionBankRepositoryImpl(getIt<QuestionBankRemoteDataSource>()),
    )
    ..registerFactory<QuestionBankCubit>(
      () => QuestionBankCubit(
        getIt<QuestionBankRepository>(),
        schedule: scheduleBankSearch,
      ),
    )
    ..registerLazySingleton<QuestionEditorRemoteDataSource>(
      () => QuestionEditorRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<QuestionEditorRepository>(
      () =>
          QuestionEditorRepositoryImpl(getIt<QuestionEditorRemoteDataSource>()),
    )
    ..registerFactory<QuestionEditorCubit>(
      () => QuestionEditorCubit(
        getIt<QuestionEditorRepository>(),
        getIt<QuestionBankRepository>(),
      ),
    )
    ..registerLazySingleton<TeacherMockRemoteDataSource>(
      () => TeacherMockRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<TeacherMockRepository>(
      () => TeacherMockRepositoryImpl(getIt<TeacherMockRemoteDataSource>()),
    )
    ..registerLazySingleton<FindSatCourse>(
      () => FindSatCourse(getIt<CourseBuilderRepository>()),
    )
    ..registerFactory<MockOverviewCubit>(
      () => MockOverviewCubit(
        getIt<TeacherMockRepository>(),
        getIt<FindSatCourse>(),
      ),
    )
    ..registerFactoryParam<MockFormCubit, ({int setNo, int formNo}), void>(
      (key, _) => MockFormCubit(
        getIt<TeacherMockRepository>(),
        getIt<QuestionEditorRepository>(),
        getIt<FindSatCourse>(),
        setNo: key.setNo,
        formNo: key.formNo,
      ),
    )
    ..registerFactory<VideoPlayerCubit>(
      () => VideoPlayerCubit(
        getIt<VideoRepository>(),
        createVideoEngine,
        periodic: Timer.periodic,
        now: DateTime.now,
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
        (path) => getIt<SupabaseClient>().storage.from('notes').download(path),
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<NotesRepository>(
      () => NotesRepositoryImpl(getIt<NotesRemoteDataSource>()),
    )
    ..registerFactory<NotesViewerCubit>(
      () => NotesViewerCubit(
        getIt<NotesRepository>(),
        getIt<AuthRepository>(),
        DateTime.now,
      ),
    )
    ..registerLazySingleton<TeacherVideosRemoteDataSource>(
      () => TeacherVideosRemoteDataSource(
        rpc: getIt<RpcCaller>(),
        edge: getIt<EdgeCaller>(instanceName: edgeCallerInstanceName),
      ),
    )
    ..registerLazySingleton<TeacherVideosRepository>(
      () => TeacherVideosRepositoryImpl(getIt<TeacherVideosRemoteDataSource>()),
    )
    ..registerLazySingleton<VideoUploadRemoteDataSource>(
      () => VideoUploadRemoteDataSource(
        rpc: getIt<RpcCaller>(),
        edge: getIt<EdgeCaller>(instanceName: edgeCallerInstanceName),
        readSettings: () => getIt<SupabaseClient>()
            .from('settings')
            .select('key,value')
            .inFilter('key', [
              'video_upload_max_source_mb',
              'video_upload_max_duration_s',
            ]),
      ),
    )
    ..registerLazySingleton<VideoUploadRepository>(
      () => VideoUploadRepositoryImpl(getIt<VideoUploadRemoteDataSource>()),
    )
    ..registerLazySingleton<VideoPicker>(createVideoPicker)
    // Stateful (cancel flag, progress stream): a new one per upload.
    ..registerFactory<PublishVideo>(
      () => PublishVideo(
        videos: getIt<TeacherVideosRepository>(),
        uploads: getIt<VideoUploadRepository>(),
        transcoder: createVideoTranscoder(),
        uploader: HttpVideoUploader(http.Client()),
      ),
    )
    ..registerFactory<TeacherVideosCubit>(
      () => TeacherVideosCubit(getIt<TeacherVideosRepository>()),
    )
    ..registerFactory<UploadVideoCubit>(
      () => UploadVideoCubit(
        picker: getIt<VideoPicker>(),
        uploads: getIt<VideoUploadRepository>(),
        publish: getIt<PublishVideo>(),
      ),
    )
    ..registerLazySingleton<TeacherNotesRemoteDataSource>(
      () => TeacherNotesRemoteDataSource(
        rpc: (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
        readNotes: (topicId) => getIt<SupabaseClient>()
            .from('topic_assets')
            .select('id,title,subtopic_id,page_count,ready')
            .eq('topic_id', topicId)
            .eq('kind', 'notes')
            .order('sort')
            .order('id'),
        readLimit: () => getIt<SupabaseClient>()
            .from('settings')
            .select('value')
            .eq('key', 'notes_max_mb')
            .single(),
        uploadBytes: (path, bytes) async {
          await getIt<SupabaseClient>().storage
              .from('notes')
              .uploadBinary(
                path,
                bytes,
                fileOptions: const FileOptions(contentType: 'application/pdf'),
              );
        },
        removeObject: (path) async {
          await getIt<SupabaseClient>().storage.from('notes').remove([path]);
        },
      ),
    )
    ..registerLazySingleton<TeacherNotesRepository>(
      () => TeacherNotesRepositoryImpl(getIt<TeacherNotesRemoteDataSource>()),
    )
    ..registerLazySingleton<PdfPageCounter>(PdfrxPageCounter.new)
    ..registerLazySingleton<TeacherNotesActions>(
      () => TeacherNotesActions(
        getIt<TeacherNotesRepository>(),
        getIt<QuestionBankRepository>(),
        getIt<FilePickerService>(),
        getIt<PdfPageCounter>(),
      ),
    )
    ..registerFactory<TeacherNotesCubit>(
      () => TeacherNotesCubit(getIt<TeacherNotesActions>()),
    )
    ..registerLazySingleton<ReviewRemoteDataSource>(
      () => ReviewRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<ReviewRepository>(
      () => ReviewRepositoryImpl(getIt<ReviewRemoteDataSource>()),
    )
    ..registerLazySingleton<ReviewActions>(
      () => ReviewActions(getIt<ReviewRepository>()),
    )
    ..registerFactory<ReviewQueueCubit>(
      () => ReviewQueueCubit(getIt<ReviewActions>()),
    )
    ..registerFactory<ReviewReportsCubit>(
      () => ReviewReportsCubit(getIt<ReviewActions>()),
    )
    ..registerFactory<ReviewCountsCubit>(
      () => ReviewCountsCubit(getIt<ReviewActions>()),
    );
}
