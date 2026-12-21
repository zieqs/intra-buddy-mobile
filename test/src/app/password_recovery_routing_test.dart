import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/intra_buddy_app.dart';
import 'package:intra_buddy_mobile_v2/src/app/router.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/password_reset_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/enrollment/presentation/providers/enrollment_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_planner.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_sync.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthService extends Mock implements AuthService {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockUser extends Mock implements User {}

class _FakeScheduler implements LogbookReminderScheduler {
  @override
  Future<void> reschedule(List<ReminderWeek> weeks) async {}
}

User _user() {
  final user = _MockUser();
  when(() => user.id).thenReturn('student-1');
  when(() => user.email).thenReturn('student@s.unikl.edu.my');
  return user;
}

Future<ProviderContainer> _pumpApp(
  WidgetTester tester, {
  required _MockAuthService auth,
  required _MockAuthRepository repo,
}) async {
  final container = ProviderContainer(
    overrides: [
      authServiceProvider.overrideWithValue(auth),
      authRepositoryProvider.overrideWithValue(repo),
      logbookReminderSchedulerProvider.overrideWithValue(_FakeScheduler()),
      currentEnrollmentProvider.overrideWith((ref) async => null),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const IntraBuddyApp(),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  late _MockAuthService auth;
  late _MockAuthRepository repo;
  User? currentUser;

  setUp(() {
    auth = _MockAuthService();
    repo = _MockAuthRepository();
    currentUser = null;
    when(() => auth.currentUser).thenAnswer((_) => currentUser);
    when(
      () => auth.authStateChanges,
    ).thenAnswer((_) => const Stream<AuthState>.empty());
    when(() => repo.signOut()).thenAnswer((_) async => const Right(null));
  });

  testWidgets('logged-out users can open forgot and reset routes', (
    tester,
  ) async {
    final container = await _pumpApp(tester, auth: auth, repo: repo);
    final router = container.read(appRouterProvider);

    router.go('/forgot-password');
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password?'), findsOneWidget);

    router.go('/reset-password?email=student%40s.unikl.edu.my');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
  });

  testWidgets('reset route without email redirects to forgot screen', (
    tester,
  ) async {
    final container = await _pumpApp(tester, auth: auth, repo: repo);
    final router = container.read(appRouterProvider);

    router.go('/reset-password');
    await tester.pumpAndSettle();

    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.byKey(const Key('reset-code-field')), findsNothing);
  });

  testWidgets('logged-in user without recovery is redirected to dashboard', (
    tester,
  ) async {
    final container = await _pumpApp(tester, auth: auth, repo: repo);
    final router = container.read(appRouterProvider);

    currentUser = _user();
    router.go('/forgot-password');
    await tester.pumpAndSettle();

    expect(router.routerDelegate.currentConfiguration.uri.path, '/dashboard');
    expect(find.text("You're not enrolled yet"), findsOneWidget);
  });

  testWidgets('active recovery keeps reset screen instead of dashboard', (
    tester,
  ) async {
    final container = await _pumpApp(tester, auth: auth, repo: repo);
    final pending = Completer<Result<void>>();
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) => pending.future);

    unawaited(
      container
          .read(passwordResetControllerProvider.notifier)
          .resetPassword(
            email: 'student@s.unikl.edu.my',
            code: '123456',
            newPassword: 'newPass123',
          ),
    );
    expect(
      container.read(passwordResetControllerProvider).recoveryActive,
      isTrue,
    );

    currentUser = _user();
    final router = container.read(appRouterProvider);
    router.go('/reset-password?email=student%40s.unikl.edu.my');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      router.routerDelegate.currentConfiguration.uri.path,
      '/reset-password',
    );
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);

    pending.complete(
      const Left(AuthFailure('Token has expired or is invalid')),
    );
    await tester.pump();
  });
}
