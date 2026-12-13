import 'package:flutter/material.dart';
import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Scrolling, centred column used by the Prices and Assistants tabs.
class SalesPage extends StatelessWidget {
  const SalesPage({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppSpace.s4),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpace.s4,
          children: children,
        ),
      ),
    ),
  );
}

/// Bordered card, styled like the settings groups.
class SalesCard extends StatelessWidget {
  const SalesCard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: context.appColors.background,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.card),
      side: BorderSide(color: context.appColors.line),
    ),
    child: Padding(padding: const EdgeInsets.all(AppSpace.s4), child: child),
  );
}

/// Shows [message] in a SnackBar, left to right like the rest of the content.
void showSalesMessage(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.ltr)),
    );
