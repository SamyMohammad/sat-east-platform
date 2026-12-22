import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/data/repositories/notes_repository_impl.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_cubit.dart';
import 'package:sat_east_client/features/notes/presentation/cubit/notes_viewer_state.dart';

import '../notes_fixtures.dart';

void main() {
  late FakeNotesRepository repo;
  late NotesViewerCubit cubit;
  setUp(() {
    repo = FakeNotesRepository();
    cubit = NotesViewerCubit(repo);
  });
  tearDown(() => cubit.close());
  test(
    'SEC-02: ready precedes mark and repeated load marks only once',
    () async {
      final mark = Completer<Result<void>>();
      repo.pendingMark = mark.future;
      final ready = cubit.stream.firstWhere((s) => s is NotesViewerReady);
      final loading = cubit.load('a1');
      await ready;
      expect((cubit.state as NotesViewerReady).bytes, [1, 2, 3]);
      expect(repo.downloads, ['a1']);
      await cubit.load('a1');
      mark.complete(const Success(null));
      await loading;
      expect(repo.marks, ['a1']);
    },
  );
  test(
    'L-3: mark failure keeps bytes usable and reports progress error',
    () async {
      repo.markResult = const Failure(AppError('network'));
      await cubit.load('a1');
      final ready = cubit.state as NotesViewerReady;
      expect(ready.bytes, [1, 2, 3]);
      expect(ready.markError?.code, 'network');
      await cubit.load('a1');
      expect(repo.marks, ['a1']);
    },
  );
  for (final code in ['topic_locked', 'not_enrolled', 'network']) {
    test('L-3: download $code fails without marking and can retry', () async {
      repo.downloadResult = Failure(AppError(code));
      await cubit.load('a1');
      expect((cubit.state as NotesViewerFailed).error.code, code);
      expect(repo.marks, isEmpty);
      repo.downloadResult = Success(Uint8List.fromList([1]));
      await cubit.load('a1');
      expect(cubit.state, isA<NotesViewerReady>());
    });
  }
  test('SEC-02: close drops ready bytes', () async {
    await cubit.load('a1');
    await cubit.close();
    expect(cubit.state, isA<NotesViewerLoading>());
  });
  test('SEC-02: closed pending download cannot emit bytes or mark', () async {
    final pending = Completer<Result<Uint8List>>();
    repo.pendingDownload = pending.future;
    final started = Completer<void>();
    repo.onDownload = started.complete;
    final loading = cubit.load('a1');
    await started.future;
    await cubit.close();
    pending.complete(Success(Uint8List.fromList([1])));
    await loading;
    expect(repo.marks, isEmpty);
    expect(cubit.state, isA<NotesViewerLoading>());
  });
  test('SEC-02: closing while mark is pending cannot restore bytes', () async {
    final pending = Completer<Result<void>>();
    repo.pendingMark = pending.future;
    final ready = cubit.stream.firstWhere((s) => s is NotesViewerReady);
    final loading = cubit.load('a1');
    await ready;
    await cubit.close();
    pending.complete(const Failure(AppError('network')));
    await loading;
    expect(cubit.state, isA<NotesViewerLoading>());
  });
  test('L-3: stale download cannot replace another asset or mark it', () async {
    final pending = Completer<Result<Uint8List>>();
    final started = Completer<void>();
    repo
      ..pendingDownload = pending.future
      ..onDownload = started.complete;
    final old = cubit.load('a1');
    await started.future;
    repo
      ..pendingDownload = null
      ..onDownload = null;
    await cubit.load('a2');
    pending.complete(Success(Uint8List.fromList([99])));
    await old;
    expect((cubit.state as NotesViewerReady).bytes, [1, 2, 3]);
    expect(repo.marks, ['a2']);
  });
  test('L-3: a cached open skips the download and still marks', () async {
    final downloads = <String>[];
    final rpcs = <(String, Map<String, Object?>)>[];
    final cache = FakeNotesCache()
      ..entries['u1:a1'] = Uint8List.fromList([4, 2]);
    final cached = NotesViewerCubit(
      NotesRepositoryImpl(
        NotesRemoteDataSource(
          edge: (path, body) async {
            downloads.add(body['asset_id']! as String);
            return Uint8List.fromList([9]);
          },
          rpc: (fn, params) async {
            rpcs.add((fn, params));
            return fn == 'notes_access'
                ? true
                : {'notes_opened_at': '2026-12-04T00:00:00Z'};
          },
        ),
        cache: cache,
        userId: () => 'u1',
        reporter: RecordingReporter(),
      ),
    );
    addTearDown(cached.close);
    await cached.load('a1');
    expect((cached.state as NotesViewerReady).bytes, [4, 2]);
    expect(downloads, isEmpty);
    expect(rpcs.map((call) => call.$1), ['notes_access', 'mark_notes_opened']);
    expect(rpcs.last.$2, {'p_asset_id': 'a1'});
  });
  test(
    'SEC-12: a refused access check evicts the cached copy and fails',
    () async {
      final cache = FakeNotesCache()
        ..entries['u1:a1'] = Uint8List.fromList([4, 2]);
      final cached = NotesViewerCubit(
        NotesRepositoryImpl(
          NotesRemoteDataSource(
            edge: (_, _) async => Uint8List(1),
            rpc: (_, _) async => false,
          ),
          cache: cache,
          userId: () => 'u1',
          reporter: RecordingReporter(),
        ),
      );
      addTearDown(cached.close);
      await cached.load('a1');
      expect(cache.entries, isEmpty);
      expect((cached.state as NotesViewerFailed).error.code, 'forbidden');
    },
  );
}
