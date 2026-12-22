import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_editor_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_cubit.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/cubit/question_regrade_state.dart';
import 'package:sat_east_client/features/teacher/questions/presentation/regrade_copy.dart';
import 'package:sat_east_client/shared/widgets/app_banner.dart';
import 'package:sat_east_client/shared/widgets/app_dialog.dart';

/// GRD-04: offers to regrade submitted attempts after a key fix.
class EditorRegradeBanner extends StatelessWidget {
  const EditorRegradeBanner({super.key});

  Future<void> _confirm(BuildContext context) async {
    final cubit = context.read<QuestionRegradeCubit>();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: RegradeCopy.dialogTitle,
        content: const Text(RegradeCopy.dialogBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(RegradeCopy.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(RegradeCopy.action),
          ),
        ],
      ),
    );
    if (go == true) unawaited(cubit.regrade());
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<QuestionRegradeCubit, QuestionRegradeState>(
        builder: (context, state) => switch (state) {
          RegradeHidden() || RegradeLoading() => const SizedBox.shrink(),
          RegradeReady(:final preview) => AppBanner(
            message: RegradeCopy.preview(preview),
            actionLabel: RegradeCopy.action,
            onAction: () => unawaited(_confirm(context)),
          ),
          RegradeRunning() => const AppBanner(message: RegradeCopy.running),
          RegradeDone(:final result) => AppBanner(
            message: RegradeCopy.done(result),
            kind: AppBannerKind.success,
          ),
          RegradeFailed(failure: RegradeFailure.changed) => AppBanner(
            message: RegradeCopy.changed,
            kind: AppBannerKind.warning,
            actionLabel: RegradeCopy.reload,
            onAction: () {
              final editor = context.read<QuestionEditorCubit>();
              unawaited(editor.load(editor.state.draft?.id));
            },
          ),
          RegradeFailed(:final failure) => AppBanner(
            message: failure == RegradeFailure.preview
                ? RegradeCopy.previewFailed
                : RegradeCopy.regradeFailed,
            kind: AppBannerKind.error,
            actionLabel: RegradeCopy.retry,
            onAction: () =>
                unawaited(context.read<QuestionRegradeCubit>().refresh()),
          ),
        },
      );
}
