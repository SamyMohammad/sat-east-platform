import 'package:flutter/material.dart';

abstract final class GroupedReviewCopy {
  static String missed(int n) => 'Incorrect or unanswered ($n)';
  static String correct(int n) => 'Correct ($n)';
}

/// The cards of an attempt report, wrong ones first, each group under its
/// counted heading. One widget per list item, so long reports stay lazy.
List<Widget> groupedReviewSections<T>(
  BuildContext context, {
  required List<T> missed,
  required List<T> correct,
  required Widget Function(T item) card,
}) {
  // At the start of the column, like the cards: a list item with a loose width
  // would otherwise be centred.
  Widget heading(String text) => Align(
    alignment: AlignmentDirectional.centerStart,
    heightFactor: 1,
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
  return [
    if (missed.isNotEmpty) ...[
      heading(GroupedReviewCopy.missed(missed.length)),
      ...missed.map(card),
    ],
    if (correct.isNotEmpty) ...[
      heading(GroupedReviewCopy.correct(correct.length)),
      ...correct.map(card),
    ],
  ];
}
