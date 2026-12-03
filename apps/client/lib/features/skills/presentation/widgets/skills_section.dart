import 'package:flutter/material.dart';

import 'package:sat_east_client/core/theme/app_colors.dart';
import 'package:sat_east_client/core/theme/app_tokens.dart';

/// Rule above a Skills section: none, a `line` hairline, or a 2px `ink` rule
/// that opens a column.
enum SkillsSectionRule { none, thin, strong }

/// Flat Skills section (ADR-010): a top rule and vertical rhythm, no card.
class SkillsSection extends StatelessWidget {
  const SkillsSection({
    required this.child,
    this.rule = SkillsSectionRule.thin,
    super.key,
  });

  final Widget child;
  final SkillsSectionRule rule;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final side = switch (rule) {
      SkillsSectionRule.none => BorderSide.none,
      SkillsSectionRule.thin => BorderSide(color: colors.line),
      SkillsSectionRule.strong => BorderSide(
        color: colors.ink,
        width: AppStroke.strong,
      ),
    };
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: side)),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpace.s5, bottom: AppSpace.s6),
        child: child,
      ),
    );
  }
}

/// Section title (the mock's `.sec-title`), announced as a heading.
class SkillsSectionTitle extends StatelessWidget {
  const SkillsSectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(color: context.appColors.ink),
    ),
  );
}
