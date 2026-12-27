import 'package:flutter/material.dart';

import 'package:sat_east_client/core/attempts/review_question.dart';
import 'package:sat_east_client/core/math_render/math_text.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_icons.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/choice_tile.dart';

const _myAnswer = 'My answer';
const _correctAnswer = 'Correct answer';
const _explanation = 'Explanation';
const _unanswered = 'Unanswered';
const _correct = 'Correct';
const _incorrect = 'Incorrect';

/// One reviewed question. [label] is the heading ("Question 3"); keys and
/// explanations show only when [keysVisible] is true.
class ReviewQuestionCard extends StatelessWidget {
  const ReviewQuestionCard({
    required this.question,
    required this.label,
    required this.keysVisible,
    super.key,
  });
  final ReviewQuestion question;
  final String label;
  final bool keysVisible;

  bool _isChoice(String? answer) =>
      question.choices.any((choice) => choice.label == answer);

  ChoiceTileState _choiceState(String label) {
    if (label == question.myAnswer) {
      return question.isCorrect
          ? ChoiceTileState.yourAnswerCorrect
          : ChoiceTileState.yourAnswerWrong;
    }
    return keysVisible && label == question.key
        ? ChoiceTileState.correctAnswer
        : ChoiceTileState.reviewOther;
  }

  @override
  Widget build(BuildContext context) => Card(
    color: context.appColors.surface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(color: context.appColors.line),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s3,
        children: [
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          MathText(question.stemMd),
          for (final choice in question.choices)
            ChoiceTile(
              letter: choice.label,
              content: choice.bodyMd,
              state: _choiceState(choice.label),
              stackStatus:
                  AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
                  AppLayout.compact,
              animateStatus: false,
            ),
          Semantics(
            liveRegion: true,
            child: Row(
              spacing: AppSpace.s2,
              children: [
                Icon(
                  question.isCorrect ? AppIcons.correct : AppIcons.incorrect,
                  size: AppSize.iconSmall,
                  color: question.isCorrect
                      ? context.appColors.correct
                      : context.appColors.incorrect,
                ),
                Flexible(
                  child: Text(
                    question.isCorrect ? _correct : _incorrect,
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: question.isCorrect
                          ? context.appColors.correct
                          : context.appColors.incorrect,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // A choice is marked in place; the rows cover what no tile can
          // show (typed answers, no answer).
          if (!_isChoice(question.myAnswer))
            _ReviewDetailRow(
              label: _myAnswer,
              value: question.myAnswer ?? _unanswered,
            ),
          if (question.key case final key? when keysVisible && !_isChoice(key))
            _ReviewDetailRow(label: _correctAnswer, value: key),
          if (question.explanationMd case final explanation? when keysVisible)
            _ReviewDetailRow(label: _explanation, value: explanation),
        ],
      ),
    ),
  );
}

class _ReviewDetailRow extends StatelessWidget {
  const _ReviewDetailRow({required this.label, required this.value});

  static const double _labelWidth = AppSpace.s16 * 2;

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final labelWidget = Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: context.appColors.inkSecondary),
    );
    final stacked =
        AppLayout.forWidth(MediaQuery.sizeOf(context).width) ==
            AppLayout.compact ||
        MediaQuery.textScalerOf(context).scale(16) > 16;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpace.s1,
        children: [labelWidget, MathText(value)],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      spacing: AppSpace.s3,
      children: [
        SizedBox(width: _labelWidth, child: labelWidget),
        Expanded(child: MathText(value)),
      ],
    );
  }
}
