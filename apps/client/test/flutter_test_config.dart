import 'dart:async';

import 'package:sat_east_client/core/env/env.dart';

/// Tests run on the VM, where `Env.isAccessApp` would be true. Pin it to the
/// web behaviour so existing tests keep their meaning; access-app tests opt in
/// with an explicit `accessApp: true`.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  Env.accessAppOverride = false;
  await testMain();
}
