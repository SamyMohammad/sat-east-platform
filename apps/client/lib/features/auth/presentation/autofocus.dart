import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Whether an auth screen puts the cursor in its first field: on desktop, and
/// on wide web on a desktop browser. Never on touch, where it opens the
/// keyboard.
bool autofocusAuthField(BuildContext context, {bool isWeb = kIsWeb}) {
  final desktop = switch (defaultTargetPlatform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    TargetPlatform.android ||
    TargetPlatform.iOS ||
    TargetPlatform.fuchsia => false,
  };
  return desktop &&
      (!isWeb || MediaQuery.sizeOf(context).width >= AppSize.authWide);
}
