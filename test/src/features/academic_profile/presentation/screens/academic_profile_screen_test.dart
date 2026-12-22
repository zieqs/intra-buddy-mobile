import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/app/ui/primary_button.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/repositories/academic_profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/providers/academic_profile_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/screens/academic_profile_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';

const _programmes = [
  AcademicProgramme(
    id: 11,
    institute: 'MIIT',
    programmeCode: 'A28',
    programmeShortName: 'BSE2',
    levelOfStudy: 'BACHELOR',
    intraDurationWeeks: 18,
  ),
  AcademicProgramme(
    id: 12,
    institute: 'MIIT',
    programmeCode: 'A30',
    programmeShortName: 'BNS',
    levelOfStudy: 'BACHELOR',
    intraDurationWeeks: 24,
  ),
];

class _FakeAcademicProfileRepository implements AcademicProfileRepository {
  _FakeAcademicProfileRepository({
    this.completer,
    this.failCompletion = false,
    this.failureMessage = 'offline',
  });

  final Completer<void>? completer;
  final bool failCompletion;
  final String failureMessage;
  int? completedProgrammeId;
  int? completedSemesterId;
  int loadCalls = 0;

  @override
  Future<Result<List<AcademicProgramme>>> loadProgrammes() async {
    loadCalls++;
    return const Right(_programmes);
  }

  @override
  Future<Result<void>> completeProfile(
    int programmeId, {
    int? semesterId,
  }) async {
    completedProgrammeId = programmeId;
    completedSemesterId = semesterId;
    final gate = completer;
    if (gate != null) await gate.future;
    if (failCompletion) return Left(ServerFailure(failureMessage));
    return const Right(null);
  }
}

Enrollment _enrollment({int? durationWeeks}) => Enrollment(
  semesterId: 2,
  name: 'INTRA Semester March 2027',
  startDate: DateTime(2027, 3, 1),
  endDate: DateTime(2027, 8, 16),
  durationWeeks: durationWeeks,
);

Future<void> _pump(
  WidgetTester tester, {
  required _FakeAcademicProfileRepository repository,
  Future<List<AcademicProgramme>> Function()? programmes,
  Enrollment? enrollment,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        currentEnrollmentProvider.overrideWith(
          (ref) async => enrollment ?? _enrollment(durationWeeks: 18),
        ),
        academicProfileRepositoryProvider.overrideWithValue(repository),
        if (programmes != null)
          academicProgrammesProvider.overrideWith((ref) => programmes()),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: AcademicProfileScreen(
          enrollment: Enrollment(
            semesterId: 2,
            name: 'INTRA Semester March 2027',
            startDate: DateTime(2027, 3, 1),
            endDate: DateTime(2027, 8, 16),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows options and completes the selected programme', (
    tester,
  ) async {
    final repository = _FakeAcademicProfileRepository();
    await _pump(tester, repository: repository);

    expect(find.text('Choose your programme'), findsOneWidget);
    expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
    expect(find.text('BNS — 24 weeks'), findsOneWidget);

    await tester.tap(find.text('BSE2 — 18 weeks'));
    await tester.pumpAndSettle();
    expect(find.text('Ends 5 Jul 2027'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(repository.completedProgrammeId, 11);
    expect(repository.completedSemesterId, 2);
  });

  testWidgets('disables continue while saving', (tester) async {
    final completer = Completer<void>();
    final repository = _FakeAcademicProfileRepository(completer: completer);
    await _pump(tester, repository: repository);

    await tester.tap(find.text('BSE2 — 18 weeks'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);
    expect(repository.completedProgrammeId, 11);

    completer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('shows the error and keeps the selection when saving fails', (
    tester,
  ) async {
    final repository = _FakeAcademicProfileRepository(failCompletion: true);
    await _pump(tester, repository: repository);

    await tester.tap(find.text('BSE2 — 18 weeks'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "We couldn't save your programme. Check your connection and try again, or contact your coordinator.",
      ),
      findsOneWidget,
    );
    expect(find.text('18 weeks'), findsOneWidget);
  });

  testWidgets('shows coordinator guidance and sign out for a set programme', (
    tester,
  ) async {
    final repository = _FakeAcademicProfileRepository(
      failCompletion: true,
      failureMessage:
          'Your programme is already set. Contact your coordinator to change it.',
    );
    await _pump(tester, repository: repository);

    await tester.tap(find.text('BSE2 — 18 weeks'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Your current programme is not in the catalogue. Contact your coordinator to change it.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sign out'), findsOneWidget);
  });

  testWidgets('handles empty programme options with retry', (tester) async {
    final repository = _FakeAcademicProfileRepository();
    var calls = 0;
    await _pump(
      tester,
      repository: repository,
      programmes: () async {
        calls++;
        return calls == 1 ? const <AcademicProgramme>[] : _programmes;
      },
    );

    expect(find.text('No programmes available'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    final button = tester.widget<PrimaryButton>(
      find.widgetWithText(PrimaryButton, 'Continue'),
    );
    expect(button.onPressed, isNull);

    await tester.ensureVisible(find.text('Try again'));
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
  });

  testWidgets('offers retry when programmes fail to load', (tester) async {
    final repository = _FakeAcademicProfileRepository();
    var calls = 0;
    await _pump(
      tester,
      repository: repository,
      programmes: () async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return _programmes;
      },
    );

    expect(find.text("Couldn't load programmes"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(find.text('BSE2 — 18 weeks'), findsOneWidget);
  });
}
