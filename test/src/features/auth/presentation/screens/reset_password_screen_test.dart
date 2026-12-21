import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_planner.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_sync.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockAuthService extends Mock implements AuthService {}

class _FakeScheduler implements LogbookReminderScheduler {
  @override
  Future<void> reschedule(List<ReminderWeek> weeks) async {}
}

class _FakeAuthController extends AuthController {
  _FakeAuthController({this.signedOut = true});

  bool signedOut;
  int signOutCalls = 0;

  @override
  Future<bool> signOut() async {
    signOutCalls++;
    return signedOut;
  }
}

Future<GoRouter> _pumpReset(
  WidgetTester tester, {
  required _MockAuthRepository repo,
  required _MockAuthService auth,
  double textScale = 1,
  bool pushed = false,
  _FakeAuthController? authController,
}) async {
  final router = GoRouter(
    initialLocation: pushed
        ? '/forgot-password'
        : '/reset-password?email=student%40s.unikl.edu.my',
    routes: [
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const Scaffold(body: Text('FORGOT')),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) => ResetPasswordScreen(
          email: state.uri.queryParameters['email'] ?? '',
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (_, state) => Scaffold(
          body: Text('LOGIN reset=${state.uri.queryParameters['reset']}'),
        ),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        authServiceProvider.overrideWithValue(auth),
        logbookReminderSchedulerProvider.overrideWithValue(_FakeScheduler()),
        if (authController != null)
          authControllerProvider.overrideWith(() => authController),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (pushed) {
    unawaited(
      router
          .push('/reset-password?email=student%40s.unikl.edu.my')
          .then((_) {}),
    );
    await tester.pumpAndSettle();
  }
  return router;
}

Future<void> _enterFields(
  WidgetTester tester, {
  required String code,
  required String password,
  required String confirm,
}) async {
  await tester.enterText(find.byKey(const Key('reset-code-field')), code);
  await tester.enterText(
    find.byKey(const Key('reset-password-field')),
    password,
  );
  await tester.enterText(find.byKey(const Key('reset-confirm-field')), confirm);
  await tester.pump();
}

Future<void> _tapSubmit(WidgetTester tester) async {
  final button = find.byKey(const Key('reset-submit-button'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
}

void main() {
  late _MockAuthRepository repo;
  late _MockAuthService auth;

  setUp(() {
    repo = _MockAuthRepository();
    auth = _MockAuthService();
    when(() => auth.currentUser).thenReturn(null);
    when(() => repo.signOut()).thenAnswer((_) async => const Right(null));
  });

  testWidgets('renders email, code, password fields and actions', (
    tester,
  ) async {
    await _pumpReset(tester, repo: repo, auth: auth);

    expect(find.text('Reset Password'), findsWidgets);
    expect(find.textContaining('student@s.unikl.edu.my'), findsOneWidget);
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
    expect(find.byKey(const Key('reset-password-field')), findsOneWidget);
    expect(find.byKey(const Key('reset-confirm-field')), findsOneWidget);
    expect(find.text('Resend Code'), findsOneWidget);
    expect(find.text('Back to Sign In'), findsOneWidget);
  });

  testWidgets('validates code length, password length, and mismatch', (
    tester,
  ) async {
    await _pumpReset(tester, repo: repo, auth: auth);

    await _tapSubmit(tester);
    expect(find.text('Please enter the code from your email'), findsOneWidget);
    expect(find.text('Please enter a new password'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);

    await _enterFields(
      tester,
      code: '123',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    expect(find.text('Enter the 6-digit code from your email'), findsOneWidget);

    await _enterFields(
      tester,
      code: '123456',
      password: 'short',
      confirm: 'different',
    );
    await _tapSubmit(tester);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('resets password and returns to login with reset marker', (
    tester,
  ) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => repo.updatePassword(newPassword: 'newPass123'),
    ).thenAnswer((_) async => const Right(null));
    await _pumpReset(tester, repo: repo, auth: auth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.text('LOGIN reset=1'), findsOneWidget);
    verify(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).called(1);
    verify(() => repo.updatePassword(newPassword: 'newPass123')).called(1);
    verify(() => repo.signOut()).called(1);
  });

  testWidgets('shows invalid-code message and stays', (tester) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer(
      (_) async => const Left(AuthFailure('Token has expired or is invalid')),
    );
    await _pumpReset(tester, repo: repo, auth: auth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        'That code is invalid or has expired. Request a new code and try again.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
    verifyNever(
      () => repo.updatePassword(newPassword: any(named: 'newPassword')),
    );
  });

  testWidgets('allows retry after password update rejection without new code', (
    tester,
  ) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    var updateCalls = 0;
    when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer((
      _,
    ) async {
      updateCalls++;
      return updateCalls == 1
          ? const Left(
              AuthFailure(
                'Password is known to be weak and easy to guess, please pick a stronger password.',
              ),
            )
          : const Right(null);
    });
    await _pumpReset(tester, repo: repo, auth: auth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();
    expect(
      find.text(
        'This password is too weak or has appeared in a data breach. Choose a stronger password.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);

    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.text('LOGIN reset=1'), findsOneWidget);
    verify(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).called(1);
    verify(() => repo.updatePassword(newPassword: 'newPass123')).called(2);
    verify(() => repo.signOut()).called(1);
  });

  testWidgets('Resend Code requests a new code', (tester) async {
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer((_) async => const Right(null));
    await _pumpReset(tester, repo: repo, auth: auth);

    await tester.tap(find.text('Resend Code'));
    await tester.pumpAndSettle();

    verify(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).called(1);
    expect(find.text('Code sent. Check your inbox.'), findsOneWidget);
  });

  testWidgets('Back to Sign In cancels active recovery session', (
    tester,
  ) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'Password is known to be weak and easy to guess, please pick a stronger password.',
        ),
      ),
    );
    await _pumpReset(tester, repo: repo, auth: auth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Back to Sign In'));
    await tester.tap(find.text('Back to Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN reset=null'), findsOneWidget);
    verify(() => repo.signOut()).called(1);
  });

  testWidgets('does not overflow at 3x text scale', (tester) async {
    await _pumpReset(tester, repo: repo, auth: auth, textScale: 3);

    expect(tester.takeException(), isNull);
    expect(find.text('Reset Password'), findsWidgets);
  });

  testWidgets('locks code and Resend after verification', (tester) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'Password is known to be weak and easy to guess, please pick a stronger password.',
        ),
      ),
    );
    await _pumpReset(tester, repo: repo, auth: auth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    final codeField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('reset-code-field')),
        matching: find.byType(TextField),
      ),
    );
    expect(codeField.enabled, isFalse);
    final passwordField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('reset-password-field')),
        matching: find.byType(TextField),
      ),
    );
    expect(passwordField.enabled, isTrue);
    final resend = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Resend Code'),
    );
    expect(resend.onPressed, isNull);
  });

  testWidgets('retries final sign-out after update without re-updating', (
    tester,
  ) async {
    final fakeAuth = _FakeAuthController(signedOut: false);
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(
      () => repo.updatePassword(newPassword: 'newPass123'),
    ).thenAnswer((_) async => const Right(null));
    await _pumpReset(tester, repo: repo, auth: auth, authController: fakeAuth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Your password was updated, but we couldn't sign you out. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
    expect(fakeAuth.signOutCalls, 1);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    fakeAuth.signedOut = true;
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    expect(find.text('LOGIN reset=1'), findsOneWidget);
    verify(() => repo.updatePassword(newPassword: 'newPass123')).called(1);
    verify(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).called(1);
    expect(fakeAuth.signOutCalls, 2);
  });

  testWidgets('Back to Sign In reports sign-out failure and stays', (
    tester,
  ) async {
    final fakeAuth = _FakeAuthController(signedOut: false);
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'Password is known to be weak and easy to guess, please pick a stronger password.',
        ),
      ),
    );
    await _pumpReset(tester, repo: repo, auth: auth, authController: fakeAuth);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Back to Sign In'));
    await tester.tap(find.text('Back to Sign In'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        "We couldn't sign you out. Check your connection and try again.",
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
    expect(fakeAuth.signOutCalls, 1);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    fakeAuth.signedOut = true;
    await tester.ensureVisible(find.text('Back to Sign In'));
    await tester.tap(find.text('Back to Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN reset=null'), findsOneWidget);
    expect(fakeAuth.signOutCalls, 2);
  });

  testWidgets('system back is blocked while reset is in flight', (
    tester,
  ) async {
    final verify = Completer<Result<void>>();
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) => verify.future);
    when(
      () => repo.updatePassword(newPassword: 'newPass123'),
    ).thenAnswer((_) async => const Right(null));
    await _pumpReset(tester, repo: repo, auth: auth, pushed: true);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(find.byKey(const Key('reset-code-field')), findsOneWidget);
    expect(find.text('FORGOT'), findsNothing);
    verifyNever(
      () => repo.updatePassword(newPassword: any(named: 'newPassword')),
    );

    verify.complete(const Left(AuthFailure('Token has expired or is invalid')));
    await tester.pumpAndSettle();
    verifyNever(
      () => repo.updatePassword(newPassword: any(named: 'newPassword')),
    );
  });

  testWidgets('system back after verification cancels and signs out', (
    tester,
  ) async {
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) async => const Right(null));
    when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'Password is known to be weak and easy to guess, please pick a stronger password.',
        ),
      ),
    );
    await _pumpReset(tester, repo: repo, auth: auth, pushed: true);

    await _enterFields(
      tester,
      code: '123456',
      password: 'newPass123',
      confirm: 'newPass123',
    );
    await _tapSubmit(tester);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('FORGOT'), findsOneWidget);
    verify(() => repo.signOut()).called(1);
  });
}
