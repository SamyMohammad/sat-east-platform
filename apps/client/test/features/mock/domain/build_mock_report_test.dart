import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/attempts/skill_result.dart';
import 'package:sat_east_client/features/mock/domain/entities/mock_report.dart';

import '../mock_report_fakes.dart';

void main() {
  test('MCK-04: missed first, then correct, each by module then position', () {
    final report = buildMockReport([
      (
        moduleNo: 2,
        review: fakeReview(
          questions: [
            reviewQuestion('b1', correct: true),
            reviewQuestion('b2', correct: false),
          ],
        ),
      ),
      (
        moduleNo: 1,
        review: fakeReview(
          questions: [
            reviewQuestion('a1', correct: false),
            reviewQuestion('a2', correct: true),
            reviewQuestion('a3', correct: false),
          ],
        ),
      ),
    ]);
    expect(report.missed.map((q) => q.question.id), ['a1', 'a3', 'b2']);
    expect(report.correct.map((q) => q.question.id), ['a2', 'b1']);
  });

  test('MCK-04: numbers keep the original position inside the module', () {
    final report = buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(
          questions: [
            reviewQuestion('a1', correct: true),
            reviewQuestion('a2', correct: false),
            reviewQuestion('a3', correct: true),
          ],
        ),
      ),
      (
        moduleNo: 2,
        review: fakeReview(
          questions: [
            reviewQuestion('b1', correct: false),
            reviewQuestion('b2', correct: true),
          ],
        ),
      ),
    ]);
    expect(report.missed.map((q) => (q.moduleNo, q.number)), [(1, 2), (2, 1)]);
    expect(report.correct.map((q) => (q.moduleNo, q.number)), [
      (1, 1),
      (1, 3),
      (2, 2),
    ]);
  });

  test('MCK-04: skills are merged by code and sorted by name then code', () {
    final report = buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(
          questions: const [],
          skills: const [
            SkillResult(code: 'Z', name: 'Beta', correct: 1, total: 2),
            SkillResult(code: 'B', name: 'Alpha', correct: 2, total: 2),
            SkillResult(code: 'A', name: 'Alpha', correct: 0, total: 1),
          ],
        ),
      ),
      (
        moduleNo: 2,
        review: fakeReview(
          questions: const [],
          skills: const [
            SkillResult(code: 'Z', name: 'Beta', correct: 2, total: 3),
            SkillResult(code: 'C', name: 'Gamma', correct: 1, total: 1),
          ],
        ),
      ),
    ]);
    expect(report.skills, const [
      SkillResult(code: 'A', name: 'Alpha', correct: 0, total: 1),
      SkillResult(code: 'B', name: 'Alpha', correct: 2, total: 2),
      SkillResult(code: 'Z', name: 'Beta', correct: 3, total: 5),
      SkillResult(code: 'C', name: 'Gamma', correct: 1, total: 1),
    ]);
  });

  test('MCK-04: a skill in one module only is kept as it is', () {
    final report = buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(
          questions: const [],
          skills: const [
            SkillResult(code: 'ONLY', name: 'Only', correct: 1, total: 4),
          ],
        ),
      ),
      (moduleNo: 2, review: fakeReview(questions: const [])),
    ]);
    expect(report.skills, const [
      SkillResult(code: 'ONLY', name: 'Only', correct: 1, total: 4),
    ]);
  });

  test('MCK-04: all correct leaves missed empty', () {
    final report = buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(questions: [reviewQuestion('a', correct: true)]),
      ),
    ]);
    expect(report.missed, isEmpty);
    expect(report.correct, hasLength(1));
  });

  test('MCK-04: all wrong leaves correct empty', () {
    final report = buildMockReport([
      (
        moduleNo: 1,
        review: fakeReview(questions: [reviewQuestion('a', correct: false)]),
      ),
    ]);
    expect(report.correct, isEmpty);
    expect(report.missed, hasLength(1));
  });

  test('MCK-04: keys are visible only when both modules say so', () {
    MockReport build({required bool second}) => buildMockReport([
      (moduleNo: 1, review: fakeReview(questions: const [])),
      (
        moduleNo: 2,
        review: fakeReview(questions: const [], keysVisible: second),
      ),
    ]);
    expect(build(second: true).keysVisible, isTrue);
    expect(build(second: false).keysVisible, isFalse);
  });
}
