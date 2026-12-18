/// Teacher area screens inside the [TeacherShell], imported only
/// `deferred as` by `app_router.dart` so they stay out of `main.dart.js`
/// (ADR-011).
library;

import 'package:flutter/widgets.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/screens/course_builder_screen.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/screens/topic_detail_screen.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/screens/mock_form_screen.dart';
import 'package:sat_east_client/features/teacher/mock/presentation/screens/mock_overview_screen.dart';
import 'package:sat_east_client/features/teacher/notes/presentation/screens/teacher_notes_screen.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/screens/question_bank_screen.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/screens/question_editor_screen.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/screens/question_import_screen.dart';
import 'package:sat_east_client/features/teacher/review/presentation/screens/review_queue_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/screens/sales_screen.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/assistants_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/code_batch_view.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/codes_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/coupons_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/prices_tab.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/widgets/requests_tab.dart';
import 'package:sat_east_client/features/teacher/settings/presentation/screens/teacher_settings_screen.dart';
import 'package:sat_east_client/features/teacher/shell/teacher_shell.dart';
import 'package:sat_east_client/features/teacher/videos/presentation/screens/teacher_videos_screen.dart';

/// Hands the router a callback that asks the open editor whether it may be
/// left (unsaved changes).
typedef ConfirmLeaveSink = void Function(Future<bool> Function() confirmLeave);

Widget courseBuilder({String? courseId}) =>
    TeacherShell(child: CourseBuilderScreen(courseId: courseId));

Widget teacherTopic({required String courseId, required String topicId}) =>
    TeacherShell(
      child: TopicDetailScreen(courseId: courseId, topicId: topicId),
    );

Widget reviewQueue() => const TeacherShell(child: ReviewQueueScreen());

Widget mockOverview() => const TeacherShell(child: MockOverviewScreen());

Widget mockForm({required String setNo, required String formNo}) =>
    TeacherShell(
      child: MockFormScreen(setNo: setNo, formNo: formNo),
    );

Widget teacherSettings() => const TeacherShell(child: TeacherSettingsScreen());

Widget questionImport() => const TeacherShell(child: QuestionImportScreen());

Widget questionBank() => const TeacherShell(child: QuestionBankScreen());

Widget questionEditor({
  required ConfirmLeaveSink onConfirmLeave,
  String? questionId,
}) => _QuestionEditorHost(
  questionId: questionId,
  onConfirmLeave: onConfirmLeave,
);

Widget teacherNotes({required String courseId, required String topicId}) =>
    TeacherShell(
      child: TeacherNotesScreen(courseId: courseId, topicId: topicId),
    );

Widget teacherVideos({required String courseId, required String topicId}) =>
    TeacherShell(
      child: TeacherVideosScreen(courseId: courseId, topicId: topicId),
    );

// The Sales area exists only with purchase enabled, so its shell always shows
// the Sales entry (S3-7). An [assistant] sees Requests only (S3-2).
// [orderId] opens the full-screen request detail; [query] restores the filter
// and page the list was on.
Widget salesRequests({
  required bool assistant,
  Map<String, String> query = const {},
  String? orderId,
}) => TeacherShell(
  purchaseEnabled: true,
  assistant: assistant,
  child: SalesScreen(
    assistant: assistant,
    child: RequestsTab.fromRoute(
      key: ValueKey(orderId),
      query: query,
      orderId: orderId,
      canRefund: !assistant,
    ),
  ),
);

Widget salesCoupons() => const TeacherShell(
  purchaseEnabled: true,
  child: SalesScreen(child: CouponsTab()),
);

// [batchId] opens one batch; without it the batch list shows.
Widget salesCodes({String? batchId}) => TeacherShell(
  purchaseEnabled: true,
  child: SalesScreen(
    child: batchId == null
        ? const CodesTab()
        : CodeBatchView(key: ValueKey(batchId), batchId: batchId),
  ),
);

Widget salesPrices() => const TeacherShell(
  purchaseEnabled: true,
  child: SalesScreen(child: PricesTab()),
);

Widget salesAssistants() => const TeacherShell(
  purchaseEnabled: true,
  child: SalesScreen(child: AssistantsTab()),
);

/// Owns the editor's key so the router can ask it to confirm leaving
/// without naming the editor's state type.
class _QuestionEditorHost extends StatefulWidget {
  const _QuestionEditorHost({
    required this.questionId,
    required this.onConfirmLeave,
  });

  final String? questionId;
  final ConfirmLeaveSink onConfirmLeave;

  @override
  State<_QuestionEditorHost> createState() => _QuestionEditorHostState();
}

class _QuestionEditorHostState extends State<_QuestionEditorHost> {
  final _editorKey = GlobalKey<QuestionEditorScreenState>();

  @override
  void initState() {
    super.initState();
    widget.onConfirmLeave(_confirmLeave);
  }

  Future<bool> _confirmLeave() async =>
      await _editorKey.currentState?.confirmLeave() ?? true;

  @override
  Widget build(BuildContext context) => TeacherShell(
    child: QuestionEditorScreen(
      key: _editorKey,
      questionId: widget.questionId,
    ),
  );
}
