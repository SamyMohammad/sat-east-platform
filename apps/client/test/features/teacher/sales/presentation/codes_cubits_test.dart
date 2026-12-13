import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/error_codes.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/teacher/sales/domain/entities/code_batch.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batch_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/code_batches_state.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_cubit.dart';
import 'package:sat_east_client/features/teacher/sales/presentation/cubit/generate_codes_state.dart';

import '../../course_builder/builder_fixtures.dart';
import '../codes_fixtures.dart';

void main() {
  late FakeActivationCodesRepository repo;
  setUp(() => repo = FakeActivationCodesRepository());

  group('CodeBatchesCubit', () {
    test('PAY-06: load shows the first page', () async {
      repo.firstPage = pageOf(
        rows: [
          batchJson(),
          batchJson(id: 'b2'),
        ],
        total: 2,
      );
      final cubit = CodeBatchesCubit(repo);
      expect(cubit.state.phase, CodeBatchesPhase.loading);
      await cubit.load();
      expect(cubit.state.phase, CodeBatchesPhase.loaded);
      expect(cubit.state.data!.rows, hasLength(2));
      expect(repo.listCalls, [1]);
      await cubit.close();
    });

    test('PAY-06: load failure is an error with the code', () async {
      repo.listError = const AppError(ErrorCodes.network);
      final cubit = CodeBatchesCubit(repo);
      await cubit.load();
      expect(cubit.state.phase, CodeBatchesPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
      await cubit.close();
    });

    test('PAY-06: retry reloads the same page after an error', () async {
      repo.listError = const AppError(ErrorCodes.network);
      final cubit = CodeBatchesCubit(repo);
      await cubit.load(page: 2);
      repo
        ..listError = null
        ..pages[2] = pageOf(total: 21, page: 2);
      await cubit.retry();
      expect(cubit.state.phase, CodeBatchesPhase.loaded);
      expect(repo.listCalls, [2, 2]);
      await cubit.close();
    });

    test('PAY-06: nextPage and previousPage move one page', () async {
      repo
        ..pages[1] = pageOf(total: 45)
        ..pages[2] = pageOf(total: 45, page: 2)
        ..pages[3] = pageOf(total: 45, page: 3);
      final cubit = CodeBatchesCubit(repo);
      await cubit.load();
      await cubit.nextPage();
      await cubit.nextPage();
      expect(cubit.state.page, 3);
      await cubit.nextPage();
      expect(repo.listCalls, [1, 2, 3], reason: 'no page after the last');
      await cubit.previousPage();
      expect(cubit.state.page, 2);
      await cubit.previousPage();
      await cubit.previousPage();
      expect(repo.listCalls, [1, 2, 3, 2, 1]);
      await cubit.close();
    });

    test('PAY-06: paging is ignored until a page is loaded', () async {
      final cubit = CodeBatchesCubit(repo);
      await cubit.nextPage();
      await cubit.previousPage();
      expect(repo.listCalls, isEmpty);
      await cubit.close();
    });

    test('PAY-06: refresh keeps the page while it reads', () async {
      final cubit = CodeBatchesCubit(repo);
      await cubit.load();
      repo.listGate = Completer();
      final done = cubit.refresh();
      expect(cubit.state.phase, CodeBatchesPhase.loaded);
      repo.listGate!.complete(
        Success(pageOf(rows: [batchJson(id: 'new')])),
      );
      await done;
      expect(cubit.state.data!.rows.single.batchId, 'new');
      await cubit.close();
    });

    test('PAY-06: a failed refresh keeps the page', () async {
      final cubit = CodeBatchesCubit(repo);
      await cubit.load();
      repo.listError = const AppError(ErrorCodes.network);
      await cubit.refresh();
      expect(cubit.state.phase, CodeBatchesPhase.loaded);
      expect(cubit.state.data, isNotNull);
      await cubit.close();
    });

    test('PAY-06: a stale read is dropped', () async {
      final gate = Completer<Result<CodeBatchesPage>>();
      repo.listGate = gate;
      final cubit = CodeBatchesCubit(repo);
      final stale = cubit.load();
      repo
        ..listGate = null
        ..firstPage = pageOf(rows: [batchJson(id: 'fresh')]);
      await cubit.load();
      gate.complete(Success(pageOf(rows: [batchJson(id: 'old')])));
      await stale;
      expect(cubit.state.data!.rows.single.batchId, 'fresh');
      await cubit.close();
    });

    test('PAY-06: nothing is emitted after close', () async {
      final gate = Completer<Result<CodeBatchesPage>>();
      repo.listGate = gate;
      final cubit = CodeBatchesCubit(repo);
      final pending = cubit.load();
      await cubit.close();
      gate.complete(Success(pageOf()));
      await pending;
      expect(cubit.state.phase, CodeBatchesPhase.loading);
    });
  });

  group('CodeBatchCubit', () {
    test('PAY-06: load shows the batch and its codes', () async {
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      expect(cubit.state.phase, CodeBatchPhase.loaded);
      expect(cubit.state.data!.codes, hasLength(3));
      expect(repo.batchCalls, ['b1']);
      await cubit.close();
    });

    test('PAY-06: invalid_input is not found, not an error', () async {
      repo.batchError = const AppError(ErrorCodes.invalidInput);
      final cubit = CodeBatchCubit(repo);
      await cubit.load('gone');
      expect(cubit.state.phase, CodeBatchPhase.notFound);
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test('PAY-06: another failure is an error with the code', () async {
      repo.batchError = const AppError(ErrorCodes.network);
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      expect(cubit.state.phase, CodeBatchPhase.error);
      expect(cubit.state.error?.code, ErrorCodes.network);
      await cubit.close();
    });

    test('PAY-06: load again after an error reads the batch', () async {
      repo.batchError = const AppError(ErrorCodes.network);
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      repo.batchError = null;
      await cubit.load('b1');
      expect(cubit.state.phase, CodeBatchPhase.loaded);
      await cubit.close();
    });

    test('PAY-06: refresh re-reads the same batch silently', () async {
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      repo.batchGate = Completer();
      final done = cubit.refresh();
      expect(cubit.state.phase, CodeBatchPhase.loaded);
      repo.batchGate!.complete(Success(detail(codes: [redeemedCodeJson()])));
      await done;
      expect(cubit.state.data!.codes, hasLength(1));
      expect(repo.batchCalls, ['b1', 'b1']);
      await cubit.close();
    });

    test('PAY-06: refresh before load does nothing', () async {
      final cubit = CodeBatchCubit(repo);
      await cubit.refresh();
      expect(repo.batchCalls, isEmpty);
      await cubit.close();
    });

    test('PAY-06: a failed refresh keeps the codes', () async {
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      repo.batchError = const AppError(ErrorCodes.network);
      await cubit.refresh();
      expect(cubit.state.phase, CodeBatchPhase.loaded);
      await cubit.close();
    });

    test('PAY-06: the state never prints a code', () async {
      final cubit = CodeBatchCubit(repo);
      await cubit.load('b1');
      expect(cubit.state.toString(), isNot(contains('ABCDEFGH2345')));
      await cubit.close();
    });

    test('PAY-06: nothing is emitted after close', () async {
      final gate = Completer<Result<CodeBatchDetail>>();
      repo.batchGate = gate;
      final cubit = CodeBatchCubit(repo);
      final pending = cubit.load('b1');
      await cubit.close();
      gate.complete(Success(detail()));
      await pending;
      expect(cubit.state.phase, CodeBatchPhase.loading);
    });
  });

  group('GenerateCodesCubit', () {
    late FakeBuilderRepository courses;
    setUp(() => courses = FakeBuilderRepository());

    test('PAY-06: loadCourses lists every course, drafts included', () async {
      final cubit = GenerateCodesCubit(repo, courses);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, GenerateCoursesPhase.loaded);
      expect(cubit.state.courses, builderCourses);
      await cubit.close();
    });

    test('PAY-06: loadCourses failure can be retried', () async {
      courses.courses = const Failure(AppError(ErrorCodes.network));
      final cubit = GenerateCodesCubit(repo, courses);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, GenerateCoursesPhase.error);
      expect(cubit.state.coursesError?.code, ErrorCodes.network);
      courses.courses = Success(builderCourses);
      await cubit.loadCourses();
      expect(cubit.state.coursesPhase, GenerateCoursesPhase.loaded);
      await cubit.close();
    });

    test('PAY-06: generate returns the batch id', () async {
      final cubit = GenerateCodesCubit(repo, courses);
      await cubit.generate(courseId: 'c1', count: 12, label: 'Spring class');
      expect(repo.generated.single, (
        courseId: 'c1',
        count: 12,
        label: 'Spring class',
      ));
      expect(cubit.state.batchId, 'b-new');
      expect(cubit.state.generating, isFalse);
      expect(cubit.state.error, isNull);
      await cubit.close();
    });

    test('PAY-06: generate failure keeps the server code', () async {
      repo.generateResult = const Failure(AppError(ErrorCodes.network));
      final cubit = GenerateCodesCubit(repo, courses);
      await cubit.generate(courseId: 'c1', count: 1, label: 'x');
      expect(cubit.state.batchId, isNull);
      expect(cubit.state.generating, isFalse);
      expect(cubit.state.error?.code, ErrorCodes.network);
      await cubit.close();
    });

    test('PAY-06: a double tap makes one batch', () async {
      repo.generateGate = Completer();
      final cubit = GenerateCodesCubit(repo, courses);
      final first = cubit.generate(courseId: 'c1', count: 1, label: 'x');
      expect(cubit.state.generating, isTrue);
      await cubit.generate(courseId: 'c1', count: 1, label: 'x');
      repo.generateGate!.complete(const Success('b1'));
      await first;
      expect(repo.generated, hasLength(1));
      await cubit.close();
    });

    test('PAY-06: a new call clears the old error', () async {
      repo.generateResult = const Failure(AppError(ErrorCodes.network));
      final cubit = GenerateCodesCubit(repo, courses);
      await cubit.generate(courseId: 'c1', count: 1, label: 'x');
      repo.generateGate = Completer();
      final second = cubit.generate(courseId: 'c1', count: 1, label: 'x');
      expect(cubit.state.error, isNull);
      repo.generateGate!.complete(const Success('b2'));
      await second;
      expect(cubit.state.batchId, 'b2');
      await cubit.close();
    });

    test('PAY-06: nothing is emitted after close', () async {
      repo.generateGate = Completer();
      final cubit = GenerateCodesCubit(repo, courses);
      final pending = cubit.generate(courseId: 'c1', count: 1, label: 'x');
      await cubit.close();
      repo.generateGate!.complete(const Success('b1'));
      await pending;
      expect(cubit.state.batchId, isNull);
    });
  });
}
