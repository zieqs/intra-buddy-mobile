import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/widgets/programme_picker.dart';

const _bse = AcademicProgramme(
  id: 11,
  institute: 'MIIT',
  programmeCode: 'A28',
  programmeShortName: 'BSE2',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 18,
);

const _bns = AcademicProgramme(
  id: 12,
  institute: 'MIIT',
  programmeCode: 'A30',
  programmeShortName: 'BNS',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 24,
);

Future<void> _pump(
  WidgetTester tester, {
  AcademicProgramme? selected,
  DateTime? semesterStart,
  ValueChanged<AcademicProgramme?>? onChanged,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: ProgrammePicker(
          programmes: const [_bse, _bns],
          selected: selected,
          semesterStart: semesterStart,
          onChanged: onChanged ?? (_) {},
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('lists programmes with their INTRA duration', (tester) async {
    await _pump(tester);

    expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
    expect(find.text('BNS — 24 weeks'), findsOneWidget);
  });

  testWidgets('reports the selected programme', (tester) async {
    AcademicProgramme? selected;
    await _pump(tester, onChanged: (value) => selected = value);

    await tester.tap(find.text('BNS — 24 weeks'));
    await tester.pump();

    expect(selected?.id, _bns.id);
  });

  testWidgets('shows selected duration and end date from semester start', (
    tester,
  ) async {
    await _pump(tester, selected: _bse, semesterStart: DateTime(2027, 3, 1));

    expect(find.text('18 weeks'), findsOneWidget);
    expect(find.text('Ends 5 Jul 2027'), findsOneWidget);
  });

  testWidgets('shows only the duration without a semester start date', (
    tester,
  ) async {
    await _pump(tester, selected: _bns);

    expect(find.text('24 weeks'), findsOneWidget);
    expect(find.textContaining('Ends'), findsNothing);
  });
}
