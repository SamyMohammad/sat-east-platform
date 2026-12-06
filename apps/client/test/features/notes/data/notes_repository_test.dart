import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/data/repositories/notes_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../notes_fixtures.dart';

void main() {
  test('L-3: exact storage path and mark RPC contract', () async {
    final paths = <String>[];
    final calls = <(String, Map<String, Object?>)>[];
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        (path) async {
          paths.add(path);
          return Uint8List.fromList([1, 2]);
        },
        (fn, params) async {
          calls.add((fn, params));
          return {'notes_opened_at': '2026-10-27T00:00:00Z'};
        },
      ),
    );
    expect((await repo.download('t1/a1.pdf') as Success<Uint8List>).value, [
      1,
      2,
    ]);
    expect(await repo.markOpened('a1'), isA<Success<void>>());
    expect(paths, ['t1/a1.pdf']);
    expect(calls.single.$1, 'mark_notes_opened');
    expect(calls.single.$2, {'p_asset_id': 'a1'});
  });
  for (final code in [
    'topic_locked',
    'not_enrolled',
    'invalid_input',
    'not_authenticated',
  ]) {
    test('L-3: RPC $code mapped', () async {
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          (_) async => Uint8List(1),
          (_, _) async => throw PostgrestException(message: code),
        ),
      );
      expect((await repo.markOpened('a1') as Failure<void>).error.code, code);
    });
    test('L-3: Storage $code mapped', () async {
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          (_) async => throw StorageException(code, statusCode: '403'),
          (_, _) async => null,
        ),
      );
      expect(
        (await repo.download('t1/a1.pdf') as Failure<Uint8List>).error.code,
        code,
      );
    });
  }
  test('L-3: transport failures map to network', () async {
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        (_) async => throw TimeoutException('offline'),
        (_, _) async => throw TimeoutException('offline'),
      ),
    );
    expect(
      (await repo.download('t1/a1.pdf') as Failure<Uint8List>).error.code,
      'network',
    );
    expect(
      (await repo.markOpened('a1') as Failure<void>).error.code,
      'network',
    );
  });
  test('L-3: malformed mark response is internal', () async {
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource((_) async => Uint8List(1), (_, _) async => {}),
    );
    expect(
      (await repo.markOpened('a1') as Failure<void>).error.code,
      'internal',
    );
  });

  group('L-3: device cache', () {
    late FakeNotesCache cache;
    late RecordingReporter reporter;
    late List<String> downloads;
    late List<String> checks;
    late Future<bool> Function(String) exists;
    late Future<Uint8List> Function(String) download;
    String? userId;

    NotesRepositoryImpl repo() => NotesRepositoryImpl(
      NotesRemoteDataSource(
        (path) {
          downloads.add(path);
          return download(path);
        },
        (_, _) async => null,
        exists: (path) {
          checks.add(path);
          return exists(path);
        },
      ),
      cache: cache,
      userId: () => userId,
      reporter: reporter,
    );

    setUp(() {
      cache = FakeNotesCache();
      reporter = RecordingReporter();
      downloads = [];
      checks = [];
      userId = 'u1';
      exists = (_) async => true;
      download = (_) async => Uint8List.fromList([5, 6]);
    });

    test(
      'L-3: cached and allowed returns cached bytes without download',
      () async {
        cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
        final result = await repo().download('t1/a1.pdf');
        expect((result as Success<Uint8List>).value, [1, 2]);
        expect(checks, ['t1/a1.pdf']);
        expect(downloads, isEmpty);
        expect(cache.puts, isEmpty);
      },
    );

    test('L-3: cached but denied evicts and returns forbidden', () async {
      cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
      exists = (_) async => false;
      final result = await repo().download('t1/a1.pdf');
      expect((result as Failure<Uint8List>).error.code, 'forbidden');
      expect(cache.removes, ['u1:t1/a1.pdf']);
      expect(cache.entries, isEmpty);
      expect(downloads, isEmpty);
    });

    for (final (status, code) in [
      ('401', 'not_authenticated'),
      ('403', 'forbidden'),
    ]) {
      test('L-3: cached but check $status evicts and maps $code', () async {
        cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
        exists = (_) async => throw StorageException('x', statusCode: status);
        final result = await repo().download('t1/a1.pdf');
        expect((result as Failure<Uint8List>).error.code, code);
        expect(cache.entries, isEmpty);
        expect(downloads, isEmpty);
      });
    }

    test('L-3: check network error falls through to download', () async {
      cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
      exists = (_) async => throw TimeoutException('offline');
      download = (_) async => throw TimeoutException('offline');
      final result = await repo().download('t1/a1.pdf');
      expect((result as Failure<Uint8List>).error.code, 'network');
      expect(downloads, ['t1/a1.pdf']);
      expect(cache.entries, isNotEmpty);
    });

    test(
      'L-3: check network error then download success returns fresh bytes',
      () async {
        cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
        exists = (_) async => throw TimeoutException('offline');
        final result = await repo().download('t1/a1.pdf');
        expect((result as Success<Uint8List>).value, [5, 6]);
        expect(downloads, ['t1/a1.pdf']);
      },
    );

    test('L-3: miss downloads then stores under the user key', () async {
      final result = await repo().download('t1/a1.pdf');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(checks, isEmpty);
      expect(downloads, ['t1/a1.pdf']);
      await pumpEventQueue();
      expect(cache.puts, ['u1:t1/a1.pdf']);
      expect(cache.entries['u1:t1/a1.pdf'], [5, 6]);
    });

    test('L-3: failed download stores nothing', () async {
      download = (_) async =>
          throw const StorageException('x', statusCode: '403');
      final result = await repo().download('t1/a1.pdf');
      expect((result as Failure<Uint8List>).error.code, 'forbidden');
      await pumpEventQueue();
      expect(cache.puts, isEmpty);
    });

    test(
      'L-3: cache write failure still returns the bytes and reports',
      () async {
        cache.failPut = true;
        final result = await repo().download('t1/a1.pdf');
        expect((result as Success<Uint8List>).value, [5, 6]);
        await pumpEventQueue();
        expect(reporter.hints, ['Store notes cache']);
      },
    );

    test('L-3: cache read failure downloads and reports', () async {
      cache.failRead = true;
      final result = await repo().download('t1/a1.pdf');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(downloads, ['t1/a1.pdf']);
      expect(reporter.hints, ['Read notes cache']);
    });

    test('L-3: no signed-in user bypasses the cache', () async {
      userId = null;
      cache.entries['null:t1/a1.pdf'] = Uint8List.fromList([1]);
      final result = await repo().download('t1/a1.pdf');
      expect((result as Success<Uint8List>).value, [5, 6]);
      await pumpEventQueue();
      expect(checks, isEmpty);
      expect(cache.puts, isEmpty);
    });

    test('L-3: another user on the same device misses', () async {
      cache.entries['u1:t1/a1.pdf'] = Uint8List.fromList([1, 2]);
      userId = 'u2';
      final result = await repo().download('t1/a1.pdf');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(downloads, ['t1/a1.pdf']);
    });
  });
}
