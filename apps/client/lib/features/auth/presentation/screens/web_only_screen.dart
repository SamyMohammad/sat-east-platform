import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Shown to teachers and assistants in the access app (Android/iOS), where
/// the teacher area is not available: the website is the only place for it.
class WebOnlyScreen extends StatelessWidget {
  const WebOnlyScreen({super.key});

  @override
  Widget build(BuildContext context) => AuthCard(
    footer: LoadingButton(
      label: 'Sign out',
      variant: AppButtonVariant.secondary,
      expanded: true,
      onPressed: context.read<AuthCubit>().signOut,
    ),
    children: [
      Text(
        'Please use the website for the teacher area',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    ],
  );
}
