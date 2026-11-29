import 'package:sat_east_client/core/secure_screen/data/noop_secure_screen.dart';
import 'package:sat_east_client/core/secure_screen/domain/secure_screen.dart';

/// Non-web builds never use the browser implementation.
SecureScreen createWebSecureScreen() => const NoopSecureScreen();
