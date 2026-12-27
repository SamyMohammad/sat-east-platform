/// The speeds the player offers, slowest first.
const playbackRates = <double>[0.75, 1, 1.25, 1.5, 1.75, 2];

/// The viewer's last speed and volume, kept on this device.
abstract interface class PlayerPreferences {
  /// One of [playbackRates].
  double get rate;

  /// From 0 (silent) to 1.
  double get volume;

  Future<void> saveRate(double rate);
  Future<void> saveVolume(double volume);
}

/// Forgets on restart; the default where nothing is stored.
class MemoryPlayerPreferences implements PlayerPreferences {
  @override
  double rate = 1;

  @override
  double volume = 1;

  @override
  Future<void> saveRate(double rate) async => this.rate = rate;

  @override
  Future<void> saveVolume(double volume) async => this.volume = volume;
}
