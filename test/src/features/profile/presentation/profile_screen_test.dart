import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/domain/entities/student_profile.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/domain/repositories/profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/presentation/providers/profile_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/presentation/screens/profile_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/domain/entities/enrollment.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';

class _FakeProfileRepository implements ProfileRepository {
  _FakeProfileRepository({this.profile, this.loadGate});

  final StudentProfile? profile;
  final Completer<void>? loadGate;

  @override
  Future<Result<StudentProfile>> loadProfile() async {
    final gate = loadGate;
    if (gate != null) await gate.future;
    return Right(
      profile ??
          const StudentProfile(
            id: 'u1',
            email: 'student@s.unikl.edu.my',
            fullName: 'Aisyah Abdullah',
            studentId: 'B032310001',
          ),
    );
  }

  @override
  Future<Result<StudentProfile>> updateProfile({
    required String fullName,
    String? phoneNumber,
  }) async => Right(
    StudentProfile(
      id: 'u1',
      email: 'student@s.unikl.edu.my',
      fullName: fullName,
      phoneNumber: phoneNumber,
    ),
  );
}

GoRouter _router() => GoRouter(
  initialLocation: '/profile',
  routes: [
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/my-documents',
      builder: (context, state) =>
          const Scaffold(body: Text('Document library')),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const Scaffold(body: Text('Settings page')),
    ),
  ],
);

Future<void> _pumpProfile(
  WidgetTester tester,
  GoRouter router, {
  Future<Enrollment?> Function()? loadEnrollment,
  ProfileRepository? repository,
  bool settle = true,
}) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        authUserIdProvider.overrideWithValue('student-1'),
        profileRepositoryProvider.overrideWithValue(
          repository ?? _FakeProfileRepository(),
        ),
        currentEnrollmentProvider.overrideWith(
          (ref) async => loadEnrollment == null
              ? Enrollment(
                  semesterId: 1,
                  name: 'INTRA Session 1 2026/2027',
                  startDate: DateTime(2026, 11, 1),
                  endDate: DateTime(2027, 2, 7),
                  isActive: true,
                )
              : await loadEnrollment(),
        ),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  if (settle) await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the enrolled INTRA session', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(tester, router);

    expect(find.text('INTRA Session'), findsOneWidget);
    expect(find.text('INTRA Session 1 2026/2027'), findsOneWidget);
  });

  testWidgets('shows the student programme', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(
      tester,
      router,
      repository: _FakeProfileRepository(
        profile: const StudentProfile(
          id: 'u1',
          email: 'student@s.unikl.edu.my',
          fullName: 'Aisyah Abdullah',
          studentId: 'B032310001',
          programmeShortName: 'BSE',
        ),
      ),
    );

    expect(find.text('Programme'), findsOneWidget);
    expect(find.text('BSE'), findsOneWidget);
  });

  testWidgets('orders personal details before session and links', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(tester, router);

    final detailsY = tester.getTopLeft(find.text('Full Name')).dy;
    final sessionY = tester.getTopLeft(find.text('INTRA Session')).dy;
    final documentsY = tester.getTopLeft(find.text('My documents')).dy;

    expect(detailsY, lessThan(sessionY));
    expect(sessionY, lessThan(documentsY));
  });

  testWidgets('retries when the INTRA session fails to load', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    var loads = 0;
    await _pumpProfile(
      tester,
      router,
      loadEnrollment: () async {
        loads++;
        if (loads == 1) throw const ServerFailure('offline');
        return Enrollment(
          semesterId: 1,
          name: 'INTRA Session 1 2026/2027',
          startDate: DateTime(2026, 11, 1),
          endDate: DateTime(2027, 2, 7),
          isActive: true,
        );
      },
    );

    expect(find.text("Couldn't load your session"), findsOneWidget);
    await tester.tap(find.byTooltip('Retry'));
    await tester.pumpAndSettle();

    expect(loads, 2);
    expect(find.text('INTRA Session 1 2026/2027'), findsOneWidget);
    expect(find.text("Couldn't load your session"), findsNothing);
  });

  testWidgets('opens the document library from the profile', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(tester, router);

    await tester.tap(find.text('My documents'));
    await tester.pumpAndSettle();

    expect(find.text('Document library'), findsOneWidget);
  });

  testWidgets('opens settings from the profile', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(tester, router);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Settings page'), findsOneWidget);
  });

  testWidgets('labels profile app-bar actions', (tester) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(tester, router);

    expect(find.byTooltip('Edit profile'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit profile'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Cancel editing'), findsOneWidget);
    expect(find.byTooltip('Save profile'), findsOneWidget);
  });

  testWidgets('shows a placeholder when the full name is blank', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    await _pumpProfile(
      tester,
      router,
      repository: _FakeProfileRepository(
        profile: const StudentProfile(
          id: 'u1',
          email: 'student@s.unikl.edu.my',
          fullName: '   ',
        ),
      ),
    );

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('?'), findsOneWidget);
  });

  testWidgets('disables editing while the profile is still loading', (
    tester,
  ) async {
    final router = _router();
    addTearDown(router.dispose);
    final gate = Completer<void>();
    addTearDown(() {
      if (!gate.isCompleted) gate.complete();
    });
    await _pumpProfile(
      tester,
      router,
      repository: _FakeProfileRepository(loadGate: gate),
      settle: false,
    );
    await tester.pump();

    final editButton = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.edit),
    );
    expect(editButton.onPressed, isNull);

    gate.complete();
    await tester.pumpAndSettle();
  });
}
