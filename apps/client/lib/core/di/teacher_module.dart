import 'package:get_it/get_it.dart';
import 'package:http/http.dart' as http;
import 'package:sat_east_client/core/files/file_picker_service.dart';
import 'package:sat_east_client/core/supabase/edge_caller.dart';
import 'package:sat_east_client/core/supabase/rpc_caller.dart';
import 'package:sat_east_client/features/payments/data/datasources/payment_notify_remote_data_source.dart';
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
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_bank_repository.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_editor_repository.dart';
import 'package:sat_east_client/features/teacher/questions/domain/repositories/question_import_repository.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_bank_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_import_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/review/data/datasources/review_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/review/data/repositories/review_repository_impl.dart';
import 'package:sat_east_client/features/teacher/review/domain/repositories/review_repository.dart';
import 'package:sat_east_client/features/teacher/review/domain/usecases/review_actions.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_counts_cubit.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_queue_cubit.dart';
import 'package:sat_east_client/features/teacher/review/presentation/cubit/review_reports_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/activation_codes_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/coupons_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/datasources/sales_remote_data_source.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/activation_codes_repository_impl.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/coupons_repository_impl.dart';
import 'package:sat_east_client/features/teacher/sales/data/repositories/sales_repository_impl.dart';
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
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/payment_requests_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/proof_image_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/refund_window_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/request_decision_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/sales_count_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/transfer_details_cubit.dart';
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
import 'package:supabase_flutter/supabase_flutter.dart';

/// Teacher area registrations (ADR-011). Loaded only through
/// `ensureTeacher()` in `injection.dart`, so none of these types reach
/// `main.dart.js`.
///
/// Idempotent: returns early when [ReviewCountsCubit] is already registered
/// (by an earlier call, or by fakes in tests).
void registerTeacher(GetIt getIt) {
  if (getIt.isRegistered<ReviewCountsCubit>()) return;
  getIt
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
    ..registerLazySingleton<SalesRemoteDataSource>(
      () => SalesRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
        (path) => getIt<SupabaseClient>().storage
            .from('payment-proofs')
            .download(path),
      ),
    )
    ..registerLazySingleton<SalesRepository>(
      () => SalesRepositoryImpl(
        getIt<SalesRemoteDataSource>(),
        getIt<PaymentNotifyRemoteDataSource>(),
      ),
    )
    ..registerFactory<SalesCountCubit>(
      () => SalesCountCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<PaymentRequestsCubit>(
      () => PaymentRequestsCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<RequestDecisionCubit>(
      () => RequestDecisionCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<ProofImageCubit>(
      () => ProofImageCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<CoursePricesCubit>(
      () => CoursePricesCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<TransferDetailsCubit>(
      () => TransferDetailsCubit(getIt<SalesRepository>()),
    )
    ..registerFactory<AssistantsCubit>(
      () => AssistantsCubit(getIt<SalesRepository>()),
    )
    ..registerLazySingleton<CouponsRemoteDataSource>(
      () => CouponsRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<CouponsRepository>(
      () => CouponsRepositoryImpl(getIt<CouponsRemoteDataSource>()),
    )
    ..registerFactory<CouponsCubit>(
      () => CouponsCubit(getIt<CouponsRepository>()),
    )
    ..registerFactory<CouponFormCubit>(
      () => CouponFormCubit(
        getIt<CouponsRepository>(),
        getIt<CourseBuilderRepository>(),
      ),
    )
    ..registerLazySingleton<ActivationCodesRemoteDataSource>(
      () => ActivationCodesRemoteDataSource(
        (fn, params) => getIt<SupabaseClient>().rpc(fn, params: params),
      ),
    )
    ..registerLazySingleton<ActivationCodesRepository>(
      () => ActivationCodesRepositoryImpl(
        getIt<ActivationCodesRemoteDataSource>(),
      ),
    )
    ..registerFactory<CodeBatchesCubit>(
      () => CodeBatchesCubit(getIt<ActivationCodesRepository>()),
    )
    ..registerFactory<CodeBatchCubit>(
      () => CodeBatchCubit(getIt<ActivationCodesRepository>()),
    )
    ..registerFactory<GenerateCodesCubit>(
      () => GenerateCodesCubit(
        getIt<ActivationCodesRepository>(),
        getIt<CourseBuilderRepository>(),
      ),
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
    ..registerFactory<RefundWindowCubit>(
      () => RefundWindowCubit(getIt<TeacherSettingsRepository>()),
    )
    ..registerFactory<DeleteStudentCubit>(
      () => DeleteStudentCubit(getIt<TeacherSettingsRepository>()),
    )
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
    ..registerFactory<QuestionRegradeCubit>(
      () => QuestionRegradeCubit(getIt<QuestionEditorRepository>()),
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
        edge: getIt<EdgeCaller>(instanceName: notesEdgeCallerInstanceName),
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
