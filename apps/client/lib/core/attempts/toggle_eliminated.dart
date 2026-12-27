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
