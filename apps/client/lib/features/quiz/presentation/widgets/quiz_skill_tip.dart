import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/quiz/presentation/quiz_copy.dart';

/// One-line pointer at the weakest skill of the attempt.
class QuizSkillTip extends StatelessWidget {
  const QuizSkillTip({required this.skillName, super.key});

  final String skillName;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final style = Theme.of(context).textTheme.bodyMedium;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.s4,
          vertical: AppSpace.s3,
        ),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: QuizCopy.tipLead,
                style: TextStyle(
                  color: colors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
              TextSpan(text: QuizCopy.tip(skillName)),
            ],
          ),
          style: style?.copyWith(color: colors.inkSecondary),
        ),
      ),
    );
  }
}
