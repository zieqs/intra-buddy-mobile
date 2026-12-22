import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/repositories/academic_profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/academic_profile_gate.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/providers/academic_profile_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';

const _programme = AcademicProgramme(
  id: 11,
  institute: 'MIIT',
  programmeCode: 'A28',
  programmeShortName: 'BSE2',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 18,
);

class _FakeAcademicProfileRepository implements AcademicProfileRepository {
  @override
  Future<Result<List<AcademicProgramme>>> loadProgrammes() async =>
      const Right([_programme]);

  @override
  Future<Result<void>> completeProfile(int programmeId) async =>
      const Right(null);
}

Enrollment _enrollment({int? durationWeeks}) => Enrollment(
  semesterId: 2,
  name: 'INTRA Semester March 2027',
  startDate: DateTime(2027, 3, 1),
  endDate: DateTime(2027, 8, 16),
  durationWeeks: durationWeeks,
);

Future<void> _pump(WidgetTester tester, Enrollment? enrollment) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        currentEnrollmentProvider.overrideWith((ref) async => enrollment),
        academicProfileRepositoryProvider.overrideWithValue(
          _FakeAcademicProfileRepository(),
        ),
      ],
      child: const MaterialApp(
        home: AcademicProfileGate(child: Text('the app')),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the app when the enrollment has a duration', (
    tester,
  ) async {
    await _pump(tester, _enrollment(durationWeeks: 24));

    expect(find.text('the app'), findsOneWidget);
    expect(find.text('Choose your programme'), findsNothing);
  });

  testWidgets('shows the programme chooser when duration is missing', (
    tester,
  ) async {
    await _pump(tester, _enrollment());

    expect(find.text('the app'), findsNothing);
    expect(find.text('Choose your programme'), findsOneWidget);
    expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
  });
}
