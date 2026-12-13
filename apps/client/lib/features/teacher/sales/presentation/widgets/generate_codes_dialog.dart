import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/di/injection.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/teacher_course.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/codes_copy.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_state.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';
import 'package:sat_east_client/shared/widgets/dialog_error_notice.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Opens the generate form. Returns the new batch's id, or null when the
/// teacher cancelled. [onUnconfirmed] runs when the answer was lost
/// (`network` or `internal`): the batch may exist, so the caller refreshes
/// its list while the dialog stays open.
Future<String?> showGenerateCodesDialog(
  BuildContext context, {
  required int maxCount,
  required VoidCallback onUnconfirmed,
}) => showDialog<String>(
  context: context,
  builder: (_) => BlocProvider<GenerateCodesCubit>(
    create: (_) {
      final cubit = getIt<GenerateCodesCubit>();
      unawaited(cubit.loadCourses());
      return cubit;
    },
    child: _GenerateCodesDialog(
      maxCount: maxCount,
      onUnconfirmed: onUnconfirmed,
    ),
  ),
);

class _GenerateCodesDialog extends StatefulWidget {
  const _GenerateCodesDialog({
    required this.maxCount,
    required this.onUnconfirmed,
  });

  final int maxCount;
  final VoidCallback onUnconfirmed;

  @override
  State<_GenerateCodesDialog> createState() => _GenerateCodesDialogState();
}

class _GenerateCodesDialogState extends State<_GenerateCodesDialog> {
  final _count = TextEditingController();
  final _label = TextEditingController();
  String? _courseId;
  bool _submitted = false;

  @override
  void dispose() {
    _count.dispose();
    _label.dispose();
    super.dispose();
  }

  int? get _countValue {
    final number = int.tryParse(_count.text.trim());
    if (number == null || number < 1 || number > widget.maxCount) return null;
    return number;
  }

  String get _labelText => _label.text.trim();

  void _submit() {
    setState(() => _submitted = true);
    final count = _countValue;
    final courseId = _courseId;
    if (courseId == null || count == null || _labelText.isEmpty) return;
    unawaited(
      context.read<GenerateCodesCubit>().generate(
        courseId: courseId,
        count: count,
        label: _labelText,
      ),
    );
  }

  bool _isDraft(List<TeacherCourse> courses) {
    for (final course in courses) {
      if (course.id == _courseId) return !course.isPublished;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<GenerateCodesCubit, GenerateCodesState>(
        listenWhen: (a, b) =>
            a.batchId != b.batchId || (a.error != b.error && b.error != null),
        listener: (context, state) {
          final batchId = state.batchId;
          if (batchId != null) {
            Navigator.of(context).pop(batchId);
            return;
          }
          final code = state.error?.code;
          if (code == ErrorCodes.network || code == ErrorCodes.internal) {
            widget.onUnconfirmed();
          }
        },
        builder: (context, state) {
          final theme = Theme.of(context);
          final error = state.error;
          final ready = state.coursesPhase == GenerateCoursesPhase.loaded;
          return PopScope(
            canPop: !state.generating,
            child: AppDialog(
              title: CodesCopy.generateTitle,
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpace.s4,
                children: [
                  if (error != null)
                    DialogErrorNotice(
                      key: const Key('codes-generate-error'),
                      message: CodesCopy.generateError(error.code),
                    ),
                  if (state.coursesPhase == GenerateCoursesPhase.error)
                    DialogErrorNotice(
                      key: const Key('codes-courses-error'),
                      message: CodesCopy.coursesLoadError,
                      actionLabel: CodesCopy.retry,
                      onAction: () => unawaited(
                        context.read<GenerateCodesCubit>().loadCourses(),
                      ),
                    )
                  else
                    DropdownButtonFormField<String>(
                      key: const Key('codes-course'),
                      initialValue: _courseId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: CodesCopy.courseLabel,
                        errorText: _submitted && _courseId == null
                            ? CodesCopy.courseRequired
                            : null,
                      ),
                      items: [
                        for (final course in state.courses)
                          DropdownMenuItem(
                            value: course.id,
                            child: Text(
                              course.isPublished
                                  ? course.title
                                  : '${course.title}${CodesCopy.draftSuffix}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: state.generating || !ready
                          ? null
                          : (value) => setState(() => _courseId = value),
                    ),
                  if (_isDraft(state.courses))
                    Text(
                      CodesCopy.draftNote,
                      key: const Key('codes-draft-note'),
                      style: theme.textTheme.bodySmall,
                    ),
                  TextField(
                    key: const Key('codes-count'),
                    controller: _count,
                    enabled: !state.generating,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(4),
                    ],
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: CodesCopy.countLabel,
                      hintText: CodesCopy.countHint(widget.maxCount),
                      errorText: _submitted && _countValue == null
                          ? CodesCopy.countInvalid(widget.maxCount)
                          : null,
                      errorMaxLines: 2,
                    ),
                  ),
                  TextField(
                    key: const Key('codes-label'),
                    controller: _label,
                    enabled: !state.generating,
                    maxLength: CodesCopy.labelMaxLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    textCapitalization: TextCapitalization.sentences,
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: CodesCopy.labelLabel,
                      hintText: CodesCopy.labelHint,
                      errorText: _submitted && _labelText.isEmpty
                          ? CodesCopy.labelRequired
                          : null,
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: state.generating
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text(CodesCopy.cancel),
                ),
                LoadingButton(
                  key: const Key('codes-submit'),
                  label: CodesCopy.generate,
                  isLoading: state.generating,
                  onPressed: ready ? _submit : null,
                ),
              ],
            ),
          );
        },
      );
}
