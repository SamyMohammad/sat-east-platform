import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/attempts/skill_focus.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';

SkillResult _skill(String name, int correct, int total) =>
    SkillResult(code: name, name: name, correct: correct, total: total);

void main() {
  group('LRN-03: weakestSkill', () {
    test('picks the lowest correct/total ratio', () {
      final skills = [
        _skill('Substitution', 5, 5),
        _skill('Elimination', 3, 4),
        _skill('Word problems', 1, 3),
      ];
      expect(weakestSkill(skills), skills[2]);
    });

    test('compares ratios, not raw misses', () {
      // 2/10 misses more questions but 1/2 is the weaker ratio.
      final skills = [_skill('Wide', 8, 10), _skill('Narrow', 1, 2)];
      expect(weakestSkill(skills)?.name, 'Narrow');
    });

    test('equal ratio: more misses wins', () {
      final skills = [_skill('Small', 1, 2), _skill('Large', 2, 4)];
      expect(weakestSkill(skills)?.name, 'Large');
    });

    test('equal ratio and misses: first in list order wins', () {
      final skills = [_skill('First', 1, 2), _skill('Second', 1, 2)];
      expect(weakestSkill(skills)?.name, 'First');
    });

    test('every skill perfect: none', () {
      expect(weakestSkill([_skill('A', 3, 3), _skill('B', 2, 2)]), isNull);
    });

    test('empty: none', () {
      expect(weakestSkill(const []), isNull);
    });
  });

  group('LRN-03: skillStanding', () {
    test('perfect is mastered', () {
      expect(skillStanding(_skill('A', 5, 5), 75), SkillStanding.mastered);
    });

    test('at or above the pass mark is on track', () {
      expect(skillStanding(_skill('A', 3, 4), 75), SkillStanding.onTrack);
    });

    test('below the pass mark is below', () {
      expect(skillStanding(_skill('A', 1, 3), 75), SkillStanding.below);
      expect(skillStanding(_skill('A', 2, 3), 75), SkillStanding.below);
    });

    test('no questions is below', () {
      expect(skillStanding(_skill('A', 0, 0), 75), SkillStanding.below);
    });
  });
}
