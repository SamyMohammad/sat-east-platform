import 'package:flutter/material.dart';
import 'package:sat_east_client/core/router/student_page.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/shared/widgets/app_shell/page_gutters.dart';

/// Centred reading column shared by the mock hub and pre-exam pages.
class MockPageColumn extends StatelessWidget {
  const MockPageColumn({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final gutters = StudentPage.isInScope(context)
        ? pageGutters(context)
        : EdgeInsets.zero;
    return ListView.builder(
      primary: true,
      padding: gutters + const EdgeInsets.symmetric(vertical: AppSpace.s4),
      itemCount: children.length,
      itemBuilder: (context, index) => Align(
        alignment: Alignment.topCenter,
        child: SizedBox(
          width: AppSize.readingColumn,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpace.s4,
              0,
              AppSpace.s4,
              AppSpace.s4,
            ),
            child: children[index],
          ),
        ),
      ),
    );
  }
}
