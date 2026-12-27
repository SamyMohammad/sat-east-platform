/// [eliminated] (crossed-out choice labels per question id) with [label]
/// struck out on [questionId], or restored when it already was.
Map<String, Set<String>> toggleEliminated(
  Map<String, Set<String>> eliminated,
  String questionId,
  String label,
) {
  final labels = Set<String>.of(eliminated[questionId] ?? const {});
  if (!labels.remove(label)) labels.add(label);
  final next = Map<String, Set<String>>.of(eliminated);
  if (labels.isEmpty) {
    next.remove(questionId);
  } else {
    next[questionId] = Set.unmodifiable(labels);
  }
  return Map.unmodifiable(next);
}

/// [eliminated] with [label] restored on [questionId], for when that choice is
/// selected. The same map when it was not struck out.
Map<String, Set<String>> restoreEliminated(
  Map<String, Set<String>> eliminated,
  String questionId,
  String label,
) => (eliminated[questionId]?.contains(label) ?? false)
    ? toggleEliminated(eliminated, questionId, label)
    : eliminated;
