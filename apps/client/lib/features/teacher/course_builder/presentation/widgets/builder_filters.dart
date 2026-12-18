import 'package:flutter/material.dart';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:sat_east_client/core/theme/app_tokens.dart';
import 'package:sat_east_client/features/teacher/course_builder/domain/entities/course_tree.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_cubit.dart';
import 'package:sat_east_client/features/teacher/course_builder/presentation/cubit/course_builder_state.dart';
import 'package:sat_east_client/shared/widgets/app_chip.dart';

/// "All topics / Needs content / Drafts" chips with counts, plus the
/// collapse-all and expand-all links.
class BuilderFilters extends StatelessWidget {
  const BuilderFilters({required this.loaded, super.key});
  final CourseBuilderLoaded loaded;

  static String _label(BuilderFilter filter) => switch (filter) {
    BuilderFilter.all => 'All topics',
    BuilderFilter.needsContent => 'Needs content',
    BuilderFilter.drafts => 'Drafts',
  };

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CourseBuilderCubit>();
    final counts = loaded.tree!.filterCounts;
    final allCollapsed = loaded.tree!.units.every(
      (u) => loaded.isCollapsed(u.id),
    );
    return Wrap(
      spacing: AppSpace.s2,
      runSpacing: AppSpace.s2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final filter in BuilderFilter.values)
          Semantics(
            container: true,
            selected: loaded.filter == filter,
            child: AppChip(
              kind: AppChipKind.filter,
              label: '${_label(filter)} ${counts[filter]}',
              selected: loaded.filter == filter,
              onSelected: (_) => cubit.setFilter(filter),
            ),
          ),
        TextButton(
          onPressed: allCollapsed ? cubit.expandAll : cubit.collapseAll,
          child: Text(allCollapsed ? 'Expand all' : 'Collapse all'),
        ),
      ],
    );
  }
}
