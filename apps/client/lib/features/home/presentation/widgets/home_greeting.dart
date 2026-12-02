import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/home/presentation/home_copy.dart';

/// Greeting heading for the states without a hero (finished, expired, not
/// enrolled). The hero carries its own greeting line.
class HomeGreeting extends StatelessWidget {
  const HomeGreeting({required this.firstName, super.key});
  final String firstName;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.s1),
    child: Text(
      HomeCopy.greeting(firstName),
      style: Theme.of(context).textTheme.headlineMedium,
    ),
  );
}
