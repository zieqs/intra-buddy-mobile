import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../enrollment/presentation/semester_date_format.dart';
import '../../domain/entities/academic_programme.dart';

class ProgrammePicker extends StatelessWidget {
  const ProgrammePicker({
    super.key,
    required this.programmes,
    required this.selected,
    required this.onChanged,
    this.semesterStart,
  });

  final List<AcademicProgramme> programmes;
  final AcademicProgramme? selected;
  final ValueChanged<AcademicProgramme?> onChanged;
  final DateTime? semesterStart;

  @override
  Widget build(BuildContext context) {
    final chosen = selected;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final programme in programmes)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: context.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: chosen?.id == programme.id
                      ? AppColors.primary
                      : context.line,
                ),
              ),
              child: ListTile(
                key: ValueKey('programme-${programme.id}'),
                leading: Icon(
                  chosen?.id == programme.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: chosen?.id == programme.id
                      ? AppColors.primary
                      : context.muted,
                ),
                title: Text(
                  '${programme.programmeShortName} — ${programme.intraDurationWeeks} weeks',
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  '${programme.institute} · ${programme.levelOfStudy}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.muted,
                  ),
                ),
                onTap: () => onChanged(programme),
              ),
            ),
          ),
        if (chosen != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${chosen.intraDurationWeeks} weeks',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.primary,
                  ),
                ),
                if (semesterStart != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Ends ${formatSemesterDate(chosen.placementEnd(semesterStart!))}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}
