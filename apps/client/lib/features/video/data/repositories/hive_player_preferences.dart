import 'dart:async';

import 'package:hive_ce/hive.dart';
import 'package:sat_east_client/core/observability/error_reporter.dart';
import 'package:sat_east_client/features/video/domain/repositories/player_preferences.dart';

/// [PlayerPreferences] in the app's settings box. A storage failure is
/// reported and never stops playback.
class HivePlayerPreferences implements PlayerPreferences {
  HivePlayerPreferences(this._box, this._reporter);

  static const _rateKey = 'videoRate';
  static const _volumeKey = 'videoVolume';

  final Box<String> _box;
  final ErrorReporter _reporter;

  @override
  double get rate {
    final value = _read(_rateKey);
    return playbackRates.contains(value) ? value! : 1;
  }

  @override
  double get volume {
    final value = _read(_volumeKey);
    return value != null && value >= 0 && value <= 1 ? value : 1;
  }

  @override
  Future<void> saveRate(double rate) => _write(_rateKey, rate);

  @override
  Future<void> saveVolume(double volume) => _write(_volumeKey, volume);

  double? _read(String key) {
    try {
      return double.tryParse(_box.get(key) ?? '');
    } on Object catch (error, stack) {
      unawaited(
        _reporter.captureError(error, stack, hint: 'Read video preference'),
      );
      return null;
    }
  }

  Future<void> _write(String key, double value) async {
    try {
      await _box.put(key, '$value');
    } on Object catch (error, stack) {
      unawaited(
        _reporter.captureError(error, stack, hint: 'Save video preference'),
      );
    }
  }
}
