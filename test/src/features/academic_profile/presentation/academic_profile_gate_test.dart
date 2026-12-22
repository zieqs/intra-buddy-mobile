import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/entities/academic_programme.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/domain/repositories/academic_profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/academic_profile_gate.dart';
import 'package:intra_buddy_mobile_v2/src/features/academic_profile/presentation/providers/academic_profile_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/entities/logbook_week.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/repositories/logbook_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/providers/logbook_controller.dart';

const _programme = AcademicProgramme(
  id: 11,
  institute: 'MIIT',
  programmeCode: 'A28',
  programmeShortName: 'BSE2',
  levelOfStudy: 'BACHELOR',
  intraDurationWeeks: 18,
);

class _FakeAcademicProfileRepository implements AcademicProfileRepository {
  bool completed = false;
  final List<int?> completedSemesterIds = [];

  @override
  Future<Result<List<AcademicProgramme>>> loadProgrammes() async =>
      const Right([_programme]);

  @override
  Future<Result<void>> completeProfile(
    int programmeId, {
    int? semesterId,
  }) async {
    completedSemesterIds.add(semesterId);
    completed = true;
    return const Right(null);
  }
}

class _FakeLogbookRepository implements LogbookRepository {
  int loadCalls = 0;

  @override
  Future<Result<List<LogbookWeek>>> loadWeeks() async {
    loadCalls++;
    return const Right([]);
  }

  @override
  Future<Result<List<LogbookWeek>>> loadExistingWeeks() => loadWeeks();

  @override
  Future<Result<LogbookWeek>> toggleSubmitted(int id, bool submitted) async =>
      throw UnimplementedError();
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

  testWidgets('completion passes the enrollment semester and reloads logbook', (
    tester,
  ) async {
    final repository = _FakeAcademicProfileRepository();
    final logbookRepository = _FakeLogbookRepository();
    final container = ProviderContainer(
      retry: (retryCount, error) => null,
      overrides: [
        authUserIdProvider.overrideWithValue('student-1'),
        currentEnrollmentProvider.overrideWith(
          (ref) async => repository.completed
              ? _enrollment(durationWeeks: 18)
              : _enrollment(),
        ),
        academicProfileRepositoryProvider.overrideWithValue(repository),
        logbookRepositoryProvider.overrideWithValue(logbookRepository),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(logbookControllerProvider, (_, _) {});
    addTearDown(subscription.close);
    await container.read(logbookControllerProvider.future);
    expect(logbookRepository.loadCalls, 1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const AcademicProfileGate(child: Text('the app')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('BSE2 — 18 weeks'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(repository.completedSemesterIds, [2]);
    expect(find.text('the app'), findsOneWidget);
    expect(logbookRepository.loadCalls, greaterThan(1));
  });
}
