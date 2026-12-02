import 'package:flutter/widgets.dart';
import 'package:sat_east_client/core/secure_screen/presentation/secure_screen_cubit.dart';

/// Hands the app-wide [SecureScreenCubit] to protected widgets. Unlike a
/// `BlocProvider`, a missing scope is allowed: widget tests and the design
/// gallery then simply render unprotected.
class SecureScreenScope extends InheritedWidget {
  const SecureScreenScope({
    required this.cubit,
    required super.child,
    super.key,
  });

  final SecureScreenCubit cubit;

  static SecureScreenCubit? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SecureScreenScope>()?.cubit;

  @override
  bool updateShouldNotify(SecureScreenScope oldWidget) =>
      cubit != oldWidget.cubit;
}
