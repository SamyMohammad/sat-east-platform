import 'package:sat_east_client/core/attempts/skill_result.dart';

/// Where one skill stands against the attempt's pass mark.
enum SkillStanding { mastered, onTrack, below }

/// Perfect is [SkillStanding.mastered]; a ratio under [passMark] percent is
/// [SkillStanding.below]; anything else is [SkillStanding.onTrack]. A skill
/// with no questions shows nothing achieved, so it is [SkillStanding.below].
SkillStanding skillStanding(SkillResult skill, int passMark) {
  if (skill.total <= 0) return SkillStanding.below;
  if (skill.correct >= skill.total) {
    return SkillStanding.mastered;
  }
  // correct / total < passMark / 100, in integers.
  return skill.correct * 100 < passMark * skill.total
      ? SkillStanding.below
      : SkillStanding.onTrack;
}

/// The skill to work on next: the lowest correct/total ratio. Ties go to the
/// skill with more misses, then to the earlier one in [skills]. Null when
/// [skills] is empty or every skill is perfect.
SkillResult? weakestSkill(List<SkillResult> skills) {
  SkillResult? weakest;
  for (final skill in skills) {
    if (skill.total <= 0 || skill.correct >= skill.total) continue;
    final current = weakest;
    if (current == null || _weaker(skill, current)) weakest = skill;
  }
  return weakest;
}

bool _weaker(SkillResult a, SkillResult b) {
  // Compare a.correct / a.total with b.correct / b.total without doubles.
  final left = a.correct * b.total;
  final right = b.correct * a.total;
  if (left != right) return left < right;
  return a.total - a.correct > b.total - b.correct;
}
