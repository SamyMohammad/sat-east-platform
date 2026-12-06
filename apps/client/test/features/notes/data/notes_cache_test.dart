import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/notes/data/datasources/notes_cache.dart';

class _Reporter implements ErrorReporter {
  final hints = <String?>[];

  @override
  Future<void> captureError(
    Object error,
    StackTrace? stackTrace, {
    String? hint,
  }) async => hints.add(hint);

  @override
  Future<void> setUser(String userId) async {}

  @override
  Future<void> clearUser() async {}
}

const int _kb = 1024;
const int _mb = 1024 * _kb;

Uint8List _pdf(int size, [int fill = 1]) =>
    Uint8List.fromList(List.filled(size, fill));

void main() {
  late Directory dir;
  late LazyBox<Uint8List> bytes;
  late Box<String> index;
  late _Reporter reporter;
  late Object? capValue;
  late int capReads;
  var boxCount = 0;

  NotesCache open() => NotesCache(
    bytes: bytes,
    index: index,
    readLimit: () async {
      capReads++;
      if (capValue is Exception) throw capValue! as Exception;
      return {'value': capValue};
    },
    reporter: reporter,
    now: () => DateTime.utc(2026, 12, 4),
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notes_cache_test');
    Hive.init(dir.path);
    final n = boxCount++;
    bytes = await Hive.openLazyBox<Uint8List>('notes_pdf_$n');
    index = await Hive.openBox<String>('notes_pdf_index_$n');
    reporter = _Reporter();
    capValue = 1;
    capReads = 0;
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('L-3: put then read returns the same bytes', () async {
    final cache = open();
    await cache.put('u1', 't1/a1.pdf', _pdf(10, 7));
    expect(await cache.read('u1', 't1/a1.pdf'), _pdf(10, 7));
    expect(cache.totalBytes, 10);
  });

  test('L-3: miss returns null', () async {
    expect(await open().read('u1', 't1/a1.pdf'), isNull);
  });

  test('L-3: keys are per user, so another user misses', () async {
    final cache = open();
    await cache.put('u1', 't1/a1.pdf', _pdf(10));
    expect(await cache.read('u2', 't1/a1.pdf'), isNull);
    expect(await cache.read('u1', 't1/a1.pdf'), isNotNull);
  });

  test('L-3: least recently used entry is evicted by bytes', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(400 * _kb));
    await cache.put('u1', 'b.pdf', _pdf(400 * _kb));
    // Touch a so b is now the least recently used.
    await cache.read('u1', 'a.pdf');
    await cache.put('u1', 'c.pdf', _pdf(400 * _kb));
    expect(await cache.read('u1', 'b.pdf'), isNull);
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
    expect(await cache.read('u1', 'c.pdf'), isNotNull);
    expect(cache.totalBytes, 800 * _kb);
  });

  test('L-3: total exactly at the cap keeps every entry', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(_mb ~/ 2));
    await cache.put('u1', 'b.pdf', _pdf(_mb ~/ 2));
    expect(cache.totalBytes, _mb);
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
    expect(await cache.read('u1', 'b.pdf'), isNotNull);
  });

  test('L-3: one byte over the cap evicts the oldest entry', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(_mb ~/ 2));
    await cache.put('u1', 'b.pdf', _pdf(_mb ~/ 2 + 1));
    expect(await cache.read('u1', 'a.pdf'), isNull);
    expect(cache.totalBytes, _mb ~/ 2 + 1);
  });

  test('L-3: an entry larger than the cap is not stored', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(10));
    await cache.put('u1', 'big.pdf', _pdf(_mb + 1));
    expect(await cache.read('u1', 'big.pdf'), isNull);
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
    expect(cache.totalBytes, 10);
  });

  test('L-3: storing the same key twice does not double count', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(10));
    await cache.put('u1', 'a.pdf', _pdf(10));
    expect(cache.totalBytes, 10);
  });

  test('L-3: remove drops one entry', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(10));
    await cache.put('u1', 'b.pdf', _pdf(20));
    await cache.remove('u1', 'a.pdf');
    expect(await cache.read('u1', 'a.pdf'), isNull);
    expect(cache.totalBytes, 20);
  });

  test('L-3: clear empties every user', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(10));
    await cache.put('u2', 'a.pdf', _pdf(10));
    await cache.clear();
    expect(await cache.read('u1', 'a.pdf'), isNull);
    expect(await cache.read('u2', 'a.pdf'), isNull);
    expect(cache.totalBytes, 0);
    expect(bytes.isEmpty, isTrue);
    expect(index.isEmpty, isTrue);
  });

  test('L-3: entries and total survive a reopen', () async {
    await open().put('u1', 'a.pdf', _pdf(10, 3));
    final reopened = open();
    expect(await reopened.read('u1', 'a.pdf'), _pdf(10, 3));
    expect(reopened.totalBytes, 10);
  });

  test('L-3: index entry without bytes is dropped as a miss', () async {
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(10));
    await bytes.delete('u1:a.pdf');
    final reopened = open();
    expect(await reopened.read('u1', 'a.pdf'), isNull);
    expect(reopened.totalBytes, 0);
    expect(index.isEmpty, isTrue);
  });

  test('L-3: cap comes from settings and is read once', () async {
    capValue = 2;
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(_mb));
    await cache.put('u1', 'b.pdf', _pdf(_mb));
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
    expect(capReads, 1);
  });

  test('L-3: cap read failure falls back to the default and reports', () async {
    capValue = Exception('offline');
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(2 * _mb));
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
    expect(reporter.hints, ['Read notes cache cap']);
    expect(NotesCache.defaultMaxMb, 50);
  });

  test('L-3: invalid cap value falls back to the default', () async {
    capValue = 'fifty';
    final cache = open();
    await cache.put('u1', 'a.pdf', _pdf(2 * _mb));
    expect(await cache.read('u1', 'a.pdf'), isNotNull);
  });

  test('L-3: a byte view stores only its own bytes', () async {
    final backing = Uint8List.fromList([9, 9, 1, 2, 3, 9]);
    final cache = open();
    await cache.put('u1', 'a.pdf', Uint8List.sublistView(backing, 2, 5));
    expect(await cache.read('u1', 'a.pdf'), [1, 2, 3]);
    expect(cache.totalBytes, 3);
  });
}
