import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:sat_east_client/core/links/web_app_links.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/auth_card.dart';
import 'package:sat_east_client/features/auth/presentation/widgets/open_website_button.dart';
import 'package:sat_east_client/shared/widgets/loading_button.dart';

/// Shown to teachers and assistants in the access app (Android/iOS), where
/// the teacher area is not available: the website is the only place for it.
class WebOnlyScreen extends StatelessWidget {
  const WebOnlyScreen({super.key, this.webAppUrl});

  /// Null follows `Env.webAppUrl`.
  final String? webAppUrl;

  @override
  Widget build(BuildContext context) {
    final url = WebAppLinks(webAppUrl).home;
    return AuthCard(
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpace.s2,
        children: [
          OpenWebsiteButton(
            url: url,
            fallback: 'Open the website in your browser.',
          ),
          LoadingButton(
            label: 'Sign out',
            variant: AppButtonVariant.secondary,
            expanded: true,
            onPressed: context.read<AuthCubit>().signOut,
          ),
        ],
      ),
      children: [
        Text(
          'Please use the website for the teacher area',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        if (url != null) Text(url.host),
      ],
    );
  }
}
