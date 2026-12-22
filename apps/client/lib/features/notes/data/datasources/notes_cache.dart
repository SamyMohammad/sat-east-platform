import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';

/// Device cache for notes PDFs (P5). Bytes live in a lazy box so only the
/// opened file is read into memory; a small index box holds each entry's size
/// and last use, so eviction never has to load the PDFs.
///
/// Keys are `userId:assetId`: another user on the same device never hits an
/// entry, and a notes file never changes (a new file is a new asset), so no
/// version is needed. An entry is the copy stamped for that user. The cache
/// never decides access: the repository checks `notes_access` before serving a
/// hit.
///
/// Mutations run one after another so concurrent opens cannot corrupt the
/// running total. Methods may throw on storage errors, except [clear].
class NotesCache {
  NotesCache({
    required this._bytes,
    required this._index,
    required this._readLimit,
    required this._reporter,
    this._now = DateTime.now,
  }) {
    _tail = _reconcile();
  }

  /// Used only when `settings.notes_cache_max_mb` cannot be read or is invalid;
  /// it matches the migration's seed so a failed read keeps the intended cap.
  static const defaultMaxMb = 50;

  static const int _bytesPerMb = 1024 * 1024;

  final LazyBox<Uint8List> _bytes;
  final Box<String> _index;
  final Future<Map<String, dynamic>> Function() _readLimit;
  final ErrorReporter _reporter;
  final DateTime Function() _now;
  final _entries = <String, ({int size, int used})>{};
  late Future<void> _tail;
  int _total = 0;
  int _lastUsed = 0;
  int? _capBytes;

  /// Bytes currently cached, across all users.
  int get totalBytes => _total;

  static String _key(String userId, String assetId) => '$userId:$assetId';

  /// Cached bytes for [assetId], or null on a miss. A hit becomes the most
  /// recently used entry.
  Future<Uint8List?> read(String userId, String assetId) => _serial(() async {
    final key = _key(userId, assetId);
    final entry = _entries[key];
    if (entry == null) return null;
    final bytes = await _bytes.get(key);
    if (bytes == null) {
      await _drop(key);
      return null;
    }
    await _record(key, entry.size);
    return bytes;
  });

  /// Stores [bytes], evicting the least recently used entries until the total
  /// fits the cap. A file larger than the whole cap is not stored.
  Future<void> put(String userId, String assetId, Uint8List bytes) async {
    // Read outside the queue so a slow settings call never blocks reads.
    final cap = await _cap();
    return _serial(() async {
      final key = _key(userId, assetId);
      if (bytes.length > cap) return;
      if (_entries.containsKey(key)) await _drop(key);
      while (_total + bytes.length > cap && _entries.isNotEmpty) {
        await _drop(_oldest());
      }
      // Hive on web stores the whole backing buffer, so store an exact copy
      // when [bytes] is a view into a larger buffer.
      final exact =
          bytes.offsetInBytes == 0 &&
              bytes.lengthInBytes == bytes.buffer.lengthInBytes
          ? bytes
          : Uint8List.fromList(bytes);
      // Bytes first: an index entry without bytes is treated as a miss.
      await _bytes.put(key, exact);
      await _record(key, bytes.length);
    });
  }

  Future<void> remove(String userId, String assetId) =>
      _serial(() => _drop(_key(userId, assetId)));

  /// Empties the cache for every user (sign-out). Never throws: a failure is
  /// reported and the next start reconciles whatever is left.
  Future<void> clear() => _serial(() async {
    try {
      _entries.clear();
      _total = 0;
      await _bytes.clear();
      await _index.clear();
    } on Object catch (error, stack) {
      await _reporter.captureError(error, stack, hint: 'Clear notes cache');
    }
  });

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<int> _cap() async {
    final known = _capBytes;
    if (known != null) return known;
    try {
      final value = (await _readLimit())['value'];
      if (value is num && value > 0) {
        return _capBytes = (value * _bytesPerMb).floor();
      }
    } on Object catch (error, stack) {
      unawaited(
        _reporter.captureError(error, stack, hint: 'Read notes cache cap'),
      );
    }
    return defaultMaxMb * _bytesPerMb;
  }

  String _oldest() => _entries.entries
      .reduce((a, b) => a.value.used <= b.value.used ? a : b)
      .key;

  /// Strictly increasing, so entries stored in the same instant keep order.
  int _tick() =>
      _lastUsed = math.max(_now().microsecondsSinceEpoch, _lastUsed + 1);

  Future<void> _record(String key, int size) async {
    final used = _tick();
    final previous = _entries[key];
    _entries[key] = (size: size, used: used);
    _total += size - (previous?.size ?? 0);
    await _index.put(key, jsonEncode({'size': size, 'used': used}));
  }

  Future<void> _drop(String key) async {
    final entry = _entries.remove(key);
    if (entry != null) _total -= entry.size;
    await _bytes.delete(key);
    await _index.delete(key);
  }

  /// Loads the index and drops entries whose bytes or index row is missing or
  /// malformed (an interrupted write or a partly cleared box).
  Future<void> _reconcile() async {
    try {
      final stored = _bytes.keys.whereType<String>().toSet();
      final stale = <String>[];
      for (final key in _index.keys.whereType<String>()) {
        final entry = _parse(_index.get(key));
        if (entry == null || !stored.contains(key)) {
          stale.add(key);
          continue;
        }
        _entries[key] = entry;
        _total += entry.size;
        _lastUsed = math.max(_lastUsed, entry.used);
      }
      final orphans = stored.where((key) => !_entries.containsKey(key));
      await _bytes.deleteAll(orphans.toList());
      await _index.deleteAll(stale);
    } on Object catch (error, stack) {
      await _reporter.captureError(error, stack, hint: 'Load notes cache');
    }
  }

  static ({int size, int used})? _parse(String? raw) {
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json case {
        'size': final int size,
        'used': final int used,
      } when size >= 0) {
        return (size: size, used: used);
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}
