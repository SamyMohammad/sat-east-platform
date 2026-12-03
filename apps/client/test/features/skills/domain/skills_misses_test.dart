import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/features/skills/domain/entities/skills_overview.dart';

import '../skills_fixtures.dart';

SkillMastery _s(
  String code, {
  required int attempts,
  required int correct,
  double? mastery = 50,
}) => SkillMastery(
  code: code,
  name: code,
  domain: 'D',
  mastery: mastery,
  attempts: attempts,
  correct: correct,
  band: MasteryBand.building,
);

TrendPoint _p(int day, double mastery) =>
    TrendPoint(weekStart: DateTime.utc(2026, 10, day), mastery: mastery);

void main() {
  group('ANL-01: SkillMisses', () {
    test('ANL-01: misses_are_attempts_minus_correct', () {
      expect(_s('A', attempts: 9, correct: 6).misses, 3);
    });

    test('ANL-01: misses_never_go_below_zero', () {
      expect(_s('A', attempts: 2, correct: 5).misses, 0);
    });

    test('ANL-01: no_attempts_is_no_misses', () {
      expect(_s('A', attempts: 0, correct: 0).misses, 0);
    });
  });

  group('ANL-01: SkillsByMisses', () {
    test('ANL-01: most_misses_first', () {
      final skills = [
        _s('A', attempts: 5, correct: 4),
        _s('B', attempts: 9, correct: 2),
        _s('C', attempts: 6, correct: 3),
      ];

      expect(skills.byMisses.map((s) => s.code), ['B', 'C', 'A']);
    });

    test('ANL-01: skills_without_misses_or_attempts_are_left_out', () {
      final skills = [
        _s('A', attempts: 5, correct: 5),
        _s('B', attempts: 0, correct: 0),
        _s('C', attempts: 4, correct: 1),
      ];

      expect(skills.byMisses.map((s) => s.code), ['C']);
    });

    test('ANL-01: tie_goes_to_more_attempts', () {
      final skills = [
        _s('A', attempts: 4, correct: 2),
        _s('B', attempts: 8, correct: 6),
      ];

      expect(skills.byMisses.map((s) => s.code), ['B', 'A']);
      expect(skills.costliest?.code, 'B');
    });

    test('ANL-01: full_tie_keeps_list_order', () {
      final skills = [
        for (final code in ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'])
          _s(code, attempts: 5, correct: 3),
      ];

      expect(
        skills.byMisses.map((s) => s.code),
        ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'],
      );
      expect(skills.costliest?.code, 'A');
    });

    test('ANL-01: costliest_is_null_without_a_miss', () {
      final skills = [_s('A', attempts: 5, correct: 5)];

      expect(skills.costliest, isNull);
      expect(<SkillMastery>[].costliest, isNull);
    });

    test('ANL-01: costliest_skips_an_unrated_skill', () {
      final skills = [
        _s('THIN', attempts: 6, correct: 0, mastery: null),
        _s('A', attempts: 5, correct: 3),
      ];

      expect(skills.costliest?.code, 'A');
      expect(skills.byMisses.map((s) => s.code), ['THIN', 'A']);
    });

    test('ANL-01: costliest_is_null_when_only_unrated_skills_miss', () {
      final skills = [
        _s('THIN', attempts: 3, correct: 1, mastery: null),
        _s('A', attempts: 4, correct: 4),
      ];

      expect(skills.costliest, isNull);
      expect(skills.byMisses.map((s) => s.code), ['THIN']);
    });

    test('ANL-01: miss_share_is_relative_to_the_most_misses', () {
      final skills = [
        _s('A', attempts: 8, correct: 0),
        _s('B', attempts: 4, correct: 2),
      ];

      expect(skills.missShare(skills[0]), 1);
      expect(skills.missShare(skills[1]), .25);
    });

    test('ANL-01: miss_share_is_zero_without_misses', () {
      final skills = [_s('A', attempts: 3, correct: 3)];

      expect(skills.missShare(skills[0]), 0);
    });
  });

  group('ANL-01: SkillsOverview.practiseTopicFor', () {
    test('ANL-01: weak_skill_has_its_topic', () {
      expect(skillsOverviewFixture.practiseTopicFor('ALG.SYS'), 't2');
    });

    test('ANL-01: skill_without_a_weak_entry_has_no_topic', () {
      expect(skillsOverviewFixture.practiseTopicFor('ALG.LIN'), isNull);
    });
  });

  group('ANL-01: trend delta since the first week', () {
    test('ANL-01: span_differs_from_weekly_with_three_weeks', () {
      final trend = [_p(5, 46), _p(12, 60), _p(19, 57)];

      expect(trend.spanDelta, 11);
      expect(trend.weeklyDelta, -3);
    });
  });
}
