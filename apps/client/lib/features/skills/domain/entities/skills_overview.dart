import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// Mastery level of a skill or topic. [thin] means too few answers to rate.
enum MasteryBand { weak, building, strong, thin }

/// "X of Y questions solved" plus the number of graded answers behind it.
class SkillsSummary extends Equatable {
  const SkillsSummary({
    required this.solved,
    required this.total,
    required this.gradedAnswers,
    this.trendMinAnswers,
    this.recentAnswers = 0,
    this.recentCorrect = 0,
    this.recentWindowDays = 0,
    this.passMark,
    this.strongAt,
  });

  final int solved;
  final int total;
  final int gradedAnswers;

  /// Graded answers needed before a trend is shown, when the server says so.
  final int? trendMinAnswers;

  /// Graded answers in the last [recentWindowDays] days, and how many were
  /// correct. Zero when the server does not send them.
  final int recentAnswers;
  final int recentCorrect;
  final int recentWindowDays;

  /// The quiz pass mark (percent), when the server sends it.
  final int? passMark;

  /// Mastery (0-100) from which a skill counts as strong, when the server
  /// says so; the client draws its target line and radar ring from it.
  final int? strongAt;

  @override
  List<Object?> get props => [
    solved,
    total,
    gradedAnswers,
    trendMinAnswers,
    recentAnswers,
    recentCorrect,
    recentWindowDays,
    passMark,
    strongAt,
  ];
}

/// One skill with its mastery (0-100). A [MasteryBand.thin] skill is unrated
/// (too few answers) even when the server sends a [mastery] for it.
class SkillMastery extends Equatable {
  const SkillMastery({
    required this.code,
    required this.name,
    required this.domain,
    required this.mastery,
    required this.attempts,
    required this.band,
    this.correct,
    this.accuracy,
    this.avgTime,
    this.history = const [],
  });

  final String code;
  final String name;
  final String domain;
  final double? mastery;
  final int attempts;
  final MasteryBand band;

  /// Correct answers behind [attempts]; null when the server does not send
  /// it (older servers), and then the misses are unknown.
  final int? correct;

  /// Share of correct answers (0-100); null when there are no attempts.
  final double? accuracy;

  /// Average time per answer; null when unknown.
  final Duration? avgTime;

  /// Weekly mastery of this skill, oldest first; empty when under two weeks.
  final List<TrendPoint> history;

  @override
  List<Object?> get props => [
    code,
    name,
    domain,
    mastery,
    attempts,
    band,
    correct,
    accuracy,
    avgTime,
    history,
  ];
}

/// Wrong answers behind a skill's mastery.
extension SkillMisses on SkillMastery {
  /// `attempts - correct`, never below zero; 0 when [correct] is unknown, so
  /// such a skill never counts as losing answers.
  int get misses {
    final correct = this.correct;
    return correct == null ? 0 : math.max(0, attempts - correct);
  }

  double get missShare =>
      attempts <= 0 ? 0 : (misses / attempts).clamp(0.0, 1.0);
}

/// Where the student loses answers, for the "costs you the most" block and
/// the missed-answers chart.
extension SkillsByMisses on List<SkillMastery> {
  /// Skills with at least one known miss, most misses first; ties go to more
  /// attempts, then keep list order. Skills with unknown `correct` are left
  /// out.
  List<SkillMastery> get byMisses {
    final missed =
        [
          for (final (index, skill) in indexed)
            if (skill.misses > 0) (index, skill),
        ]..sort((a, b) {
          final byMisses = b.$2.misses.compareTo(a.$2.misses);
          if (byMisses != 0) return byMisses;
          final byAttempts = b.$2.attempts.compareTo(a.$2.attempts);
          if (byAttempts != 0) return byAttempts;
          return a.$1.compareTo(b.$1);
        });
    return [for (final (_, skill) in missed) skill];
  }

  /// The rated skill (band not thin) that costs the most answers; null when
  /// no rated skill has a miss. Thin skills still count in [byMisses].
  SkillMastery? get costliest {
    for (final skill in byMisses) {
      if (skill.band != MasteryBand.thin) return skill;
    }
    return null;
  }
}

/// Mean mastery of one domain; [mean] is null while no skill is practised.
class DomainMastery extends Equatable {
  const DomainMastery({
    required this.domain,
    required this.mean,
    required this.band,
    required this.practised,
    required this.total,
  });

  final String domain;
  final double? mean;
  final MasteryBand band;
  final int practised;
  final int total;

  @override
  List<Object?> get props => [domain, mean, band, practised, total];
}

/// Picks the strongest and the weakest domain for the radar chips.
extension DomainRanking on List<DomainMastery> {
  /// Highest mean among practised domains; null when none is practised.
  DomainMastery? get strongest => _pick(1);

  /// Lowest mean among practised domains; null unless two or more are
  /// practised and the lowest differs from the strongest.
  DomainMastery? get weakest {
    final high = strongest;
    final low = _pick(-1);
    return low == null || low == high ? null : low;
  }

  /// First domain with no practised skill, to nudge the student to start it.
  DomainMastery? get nextToStart {
    for (final d in this) {
      if (d.mean == null) return d;
    }
    return null;
  }

  DomainMastery? _pick(int direction) {
    DomainMastery? best;
    for (final d in this) {
      final mean = d.mean;
      if (mean == null) continue;
      if (best == null || (mean - best.mean!) * direction > 0) best = d;
    }
    return best;
  }
}

/// A weak skill and the topic where the student should practise it.
class WeakSkill extends Equatable {
  const WeakSkill({
    required this.code,
    required this.name,
    required this.mastery,
    required this.topicId,
    required this.topicTitle,
  });

  final String code;
  final String name;
  final double mastery;
  final String topicId;
  final String topicTitle;

  @override
  List<Object?> get props => [code, name, mastery, topicId, topicTitle];
}

/// Weekly mean mastery; [weekStart] is a calendar date (UTC midnight).
class TrendPoint extends Equatable {
  const TrendPoint({required this.weekStart, required this.mastery});

  final DateTime weekStart;
  final double mastery;

  @override
  List<Object?> get props => [weekStart, mastery];
}

/// Change across a run of weeks.
extension TrendDelta on List<TrendPoint> {
  /// Rounded change from the first to the last point (the span a sparkline
  /// shows); null with fewer than two points.
  int? get spanDelta =>
      length < 2 ? null : (last.mastery.round() - first.mastery.round());
}

/// Per-topic progress and level.
class TopicLevel extends Equatable {
  const TopicLevel({
    required this.topicId,
    required this.title,
    required this.unitTitle,
    required this.solved,
    required this.total,
    required this.level,
  });

  final String topicId;
  final String title;
  final String? unitTitle;
  final int solved;
  final int total;
  final MasteryBand level;

  @override
  List<Object?> get props => [topicId, title, unitTitle, solved, total, level];
}

/// The student's skills picture for one course (aggregates only).
class SkillsOverview extends Equatable {
  const SkillsOverview({
    required this.summary,
    required this.skills,
    required this.weak,
    required this.trend,
    required this.topics,
    this.domains = const [],
  });

  final SkillsSummary summary;
  final List<SkillMastery> skills;
  final List<WeakSkill> weak;
  final List<TrendPoint> trend;
  final List<TopicLevel> topics;

  /// Mean mastery per domain, for the radar; empty when nothing is tagged.
  final List<DomainMastery> domains;

  /// Topic to practise skill [code] in, when the server named one (only weak
  /// skills carry a topic).
  String? practiseTopicFor(String code, {Set<String> locked = const {}}) {
    for (final w in openWeak(locked)) {
      if (w.code == code) return w.topicId;
    }
    return null;
  }

  /// [weak] without the skills whose topic is [locked], in the same order.
  Iterable<WeakSkill> openWeak(Set<String> locked) =>
      weak.where((w) => !locked.contains(w.topicId));

  @override
  List<Object?> get props => [summary, skills, weak, trend, topics, domains];
}
