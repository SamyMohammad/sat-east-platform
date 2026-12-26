import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/errors/result.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_remote_data_source.dart';
import 'package:sat_east_client/features/notes/data/repositories/notes_repository_impl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../notes_fixtures.dart';

FunctionException _fn(String code, {int status = 400}) => FunctionException(
  status: status,
  details: {
    'error': {'code': code, 'message': code},
  },
);

void main() {
  test('SEC-12: the file function and mark RPC contracts', () async {
    final edges = <(String, Map<String, Object?>)>[];
    final calls = <(String, Map<String, Object?>)>[];
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        edge: (path, body) async {
          edges.add((path, body));
          return Uint8List.fromList([1, 2]);
        },
        rpc: (fn, params) async {
          calls.add((fn, params));
          return {'notes_opened_at': '2026-10-27T00:00:00Z'};
        },
      ),
    );
    expect((await repo.download('a1') as Success<Uint8List>).value, [1, 2]);
    expect(await repo.markOpened('a1'), isA<Success<void>>());
    expect(edges.single.$1, 'file');
    expect(edges.single.$2, {'asset_id': 'a1'});
    expect(calls.single.$1, 'mark_notes_opened');
    expect(calls.single.$2, {'p_asset_id': 'a1'});
  });
  test(
    'SEC-13: with no cache and a signed-in user, every open downloads',
    () async {
      var downloads = 0;
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          edge: (path, body) async {
            downloads++;
            return Uint8List.fromList([downloads]);
          },
          rpc: (fn, params) async => <String, Object?>{},
        ),
        userId: () => 'u1',
      );
      expect((await repo.download('a1') as Success<Uint8List>).value, [1]);
      expect((await repo.download('a1') as Success<Uint8List>).value, [2]);
      expect(downloads, 2);
    },
  );
  for (final code in [
    'topic_locked',
    'not_enrolled',
    'invalid_input',
    'not_authenticated',
  ]) {
    test('L-3: RPC $code mapped', () async {
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          edge: (_, _) async => Uint8List(1),
          rpc: (_, _) async => throw PostgrestException(message: code),
        ),
      );
      expect((await repo.markOpened('a1') as Failure<void>).error.code, code);
    });
  }
  for (final code in [
    'forbidden',
    'device_revoked',
    'rate_limited',
    'invalid_input',
    'not_authenticated',
  ]) {
    test('SEC-12: file function $code mapped', () async {
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          edge: (_, _) async => throw _fn(code),
          rpc: (_, _) async => null,
        ),
      );
      expect(
        (await repo.download('a1') as Failure<Uint8List>).error.code,
        code,
      );
    });
  }
  test('SEC-12: a platform failure without a JSON body is internal', () async {
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        edge: (_, _) async =>
            throw const FunctionException(status: 546, details: 'oom'),
        rpc: (_, _) async => null,
      ),
    );
    expect(
      (await repo.download('a1') as Failure<Uint8List>).error.code,
      'internal',
    );
  });
  for (final (name, value) in <(String, Object?)>[
    ('text', 'not bytes'),
    ('a map', <String, Object?>{'a': 1}),
    ('null', null),
    ('empty bytes', Uint8List(0)),
  ]) {
    test('SEC-12: $name instead of PDF bytes is internal', () async {
      final repo = NotesRepositoryImpl(
        NotesRemoteDataSource(
          edge: (_, _) async => value,
          rpc: (_, _) async => null,
        ),
      );
      expect(
        (await repo.download('a1') as Failure<Uint8List>).error.code,
        'internal',
      );
    });
  }
  test('L-3: transport failures map to network', () async {
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        edge: (_, _) async => throw TimeoutException('offline'),
        rpc: (_, _) async => throw TimeoutException('offline'),
      ),
    );
    expect(
      (await repo.download('a1') as Failure<Uint8List>).error.code,
      'network',
    );
    expect(
      (await repo.markOpened('a1') as Failure<void>).error.code,
      'network',
    );
  });
  test('L-3: malformed mark response is internal', () async {
    final repo = NotesRepositoryImpl(
      NotesRemoteDataSource(
        edge: (_, _) async => Uint8List(1),
        rpc: (_, _) async => {},
      ),
    );
    expect(
      (await repo.markOpened('a1') as Failure<void>).error.code,
      'internal',
    );
  });

  group('SEC-12: notes_access', () {
    NotesRemoteDataSource source(Future<Object?> Function() answer) =>
        NotesRemoteDataSource(
          edge: (_, _) async => Uint8List(1),
          rpc: (fn, params) async {
            expect(fn, 'notes_access');
            expect(params, {'p_asset_id': 'a1'});
            return answer();
          },
        );
    test('true and false pass through', () async {
      expect(
        (await source(() async => true).canRead('a1') as Success<bool>).value,
        isTrue,
      );
      expect(
        (await source(() async => false).canRead('a1') as Success<bool>).value,
        isFalse,
      );
    });
    for (final value in <Object?>[null, 'true', 1, <String, Object?>{}]) {
      test('a non-bool answer ($value) is internal', () async {
        expect(
          (await source(() async => value).canRead('a1') as Failure<bool>)
              .error
              .code,
          'internal',
        );
      });
    }
    test('an RPC error is mapped', () async {
      final result = await source(
        () async =>
            throw const PostgrestException(message: 'not_authenticated'),
      ).canRead('a1');
      expect((result as Failure<bool>).error.code, 'not_authenticated');
    });
  });

  group('L-3: device cache', () {
    late FakeNotesCache cache;
    late RecordingReporter reporter;
    late List<String> downloads;
    late List<String> checks;
    late Future<Object?> Function(String) access;
    late Future<Object?> Function(String) download;
    String? userId;

    NotesRepositoryImpl repo() => NotesRepositoryImpl(
      NotesRemoteDataSource(
        edge: (path, body) {
          final id = body['asset_id']! as String;
          downloads.add(id);
          return download(id);
        },
        rpc: (fn, params) {
          final id = params['p_asset_id']! as String;
          if (fn == 'notes_access') {
            checks.add(id);
            return access(id);
          }
          return Future.value();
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
      access = (_) async => true;
      download = (_) async => Uint8List.fromList([5, 6]);
    });

    test(
      'L-3: cached and allowed returns cached bytes without download',
      () async {
        cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
        final result = await repo().download('a1');
        expect((result as Success<Uint8List>).value, [1, 2]);
        expect(checks, ['a1']);
        expect(downloads, isEmpty);
        expect(cache.puts, isEmpty);
      },
    );

    test('SEC-12: cached but denied evicts and returns forbidden', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      access = (_) async => false;
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'forbidden');
      expect(cache.removes, ['u1:a1']);
      expect(cache.entries, isEmpty);
      expect(downloads, isEmpty);
    });

    for (final code in ['not_authenticated', 'forbidden']) {
      test('L-3: cached but check $code evicts and maps it', () async {
        cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
        access = (_) async => throw PostgrestException(message: code);
        final result = await repo().download('a1');
        expect((result as Failure<Uint8List>).error.code, code);
        expect(cache.entries, isEmpty);
        expect(downloads, isEmpty);
      });
    }

    test('SEC-12: a non-bool check falls through to the download', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      access = (_) async => 'maybe';
      download = (_) async => throw _fn('device_revoked');
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'device_revoked');
      expect(downloads, ['a1']);
    });

    test('L-3: check network error falls through to download', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      access = (_) async => throw TimeoutException('offline');
      download = (_) async => throw TimeoutException('offline');
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'network');
      expect(downloads, ['a1']);
      expect(cache.entries, isNotEmpty);
    });

    test('SEC-12: device_revoked on the download evicts the copy', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      access = (_) async => throw TimeoutException('offline');
      download = (_) async => throw _fn('device_revoked');
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'device_revoked');
      expect(cache.removes, ['u1:a1']);
      expect(cache.entries, isEmpty);
    });

    test('SEC-12: rate_limited on the download keeps the copy', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      access = (_) async => throw TimeoutException('offline');
      download = (_) async => throw _fn('rate_limited');
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'rate_limited');
      expect(cache.entries, isNotEmpty);
    });

    test(
      'L-3: check network error then download success returns fresh bytes',
      () async {
        cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
        access = (_) async => throw TimeoutException('offline');
        final result = await repo().download('a1');
        expect((result as Success<Uint8List>).value, [5, 6]);
        expect(downloads, ['a1']);
      },
    );

    test('SEC-12: miss downloads then stores under the asset id', () async {
      final result = await repo().download('a1');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(checks, isEmpty);
      expect(downloads, ['a1']);
      await pumpEventQueue();
      expect(cache.puts, ['u1:a1']);
      expect(cache.entries['u1:a1'], [5, 6]);
    });

    test('L-3: failed download stores nothing', () async {
      download = (_) async => throw _fn('forbidden');
      final result = await repo().download('a1');
      expect((result as Failure<Uint8List>).error.code, 'forbidden');
      await pumpEventQueue();
      expect(cache.puts, isEmpty);
    });

    test(
      'L-3: cache write failure still returns the bytes and reports',
      () async {
        cache.failPut = true;
        final result = await repo().download('a1');
        expect((result as Success<Uint8List>).value, [5, 6]);
        await pumpEventQueue();
        expect(reporter.hints, ['Store notes cache']);
      },
    );

    test('L-3: cache read failure downloads and reports', () async {
      cache.failRead = true;
      final result = await repo().download('a1');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(downloads, ['a1']);
      expect(reporter.hints, ['Read notes cache']);
    });

    test('L-3: no signed-in user bypasses the cache', () async {
      userId = null;
      cache.entries['null:a1'] = Uint8List.fromList([1]);
      final result = await repo().download('a1');
      expect((result as Success<Uint8List>).value, [5, 6]);
      await pumpEventQueue();
      expect(checks, isEmpty);
      expect(cache.puts, isEmpty);
    });

    test('L-3: another user on the same device misses', () async {
      cache.entries['u1:a1'] = Uint8List.fromList([1, 2]);
      userId = 'u2';
      final result = await repo().download('a1');
      expect((result as Success<Uint8List>).value, [5, 6]);
      expect(downloads, ['a1']);
    });
  });
}
