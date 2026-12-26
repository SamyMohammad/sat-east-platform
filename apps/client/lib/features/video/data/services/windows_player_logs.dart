import 'dart:async';

import 'package:fvp/mdk.dart' as mdk;

/// Mutes the Windows player's own logs (SEC-13, project rule: never log
/// tokens). `fvp` sets libmdk to log everything and forwards it to
/// `Logger('mdk')`; those lines include the playback URL, which carries an
/// access token, and the key URI. Nothing listens in a release build, but a
/// debug build prints them and any later log hook would collect them.
///
/// This is the only place the app touches `fvp` directly; the plugin itself is
/// registered by Flutter on Windows.
void silenceWindowsPlayerLogs() {
  _mute();
  // fvp installs its handler on a zero-delay timer when it is registered at
  // startup. That is long done by the time a video opens; muting once more
  // after the next turn of the event loop makes the order irrelevant.
  unawaited(Future<void>.delayed(Duration.zero, _mute));
}

void _mute() {
  mdk.setLogHandler(null);
  mdk.setGlobalOption('log', mdk.LogLevel.off);
}
