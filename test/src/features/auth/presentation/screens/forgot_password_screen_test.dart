import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:mocktail/mocktail.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

Future<void> _pumpForgot(
  WidgetTester tester,
  _MockAuthRepository repo, {
  double textScale = 1,
}) async {
  final router = GoRouter(
    initialLocation: '/forgot-password',
    routes: [
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, state) =>
            Scaffold(body: Text('RESET ${state.uri.queryParameters['email']}')),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('LOGIN')),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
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
}

void main() {
  late _MockAuthRepository repo;

  setUp(() {
    repo = _MockAuthRepository();
  });

  testWidgets('renders heading, email field, send button, and back link', (
    tester,
  ) async {
    await _pumpForgot(tester, repo);

    expect(find.text('Forgot Password?'), findsOneWidget);
    expect(find.byKey(const Key('forgot-email-field')), findsOneWidget);
    expect(find.text('Send Code'), findsOneWidget);
    expect(find.text('Back to Sign In'), findsOneWidget);
    expect(
      find.text(
        "If an account exists for that email, we'll send a 6-digit code.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows validation for empty and non-student emails', (
    tester,
  ) async {
    await _pumpForgot(tester, repo);

    await tester.tap(find.text('Send Code'));
    await tester.pump();
    expect(find.text('Please enter your email'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('forgot-email-field')),
      'me@gmail.com',
    );
    await tester.tap(find.text('Send Code'));
    await tester.pump();
    expect(find.text('Use your @s.unikl.edu.my email'), findsOneWidget);
  });

  testWidgets('requests a code and pushes reset screen with encoded email', (
    tester,
  ) async {
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer((_) async => const Right(null));
    await _pumpForgot(tester, repo);

    await tester.enterText(
      find.byKey(const Key('forgot-email-field')),
      'student@s.unikl.edu.my',
    );
    await tester.tap(find.text('Send Code'));
    await tester.pumpAndSettle();

    verify(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).called(1);
    expect(find.text('RESET student@s.unikl.edu.my'), findsOneWidget);
  });

  testWidgets('shows mapped SnackBar and stays on failure', (tester) async {
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'For security purposes, you can only request this after 42 seconds.',
        ),
      ),
    );
    await _pumpForgot(tester, repo);

    await tester.enterText(
      find.byKey(const Key('forgot-email-field')),
      'student@s.unikl.edu.my',
    );
    await tester.tap(find.text('Send Code'));
    await tester.pumpAndSettle();

    expect(
      find.text('Too many attempts. Please wait a moment and try again.'),
      findsOneWidget,
    );
    expect(find.text('Forgot Password?'), findsOneWidget);
  });

  testWidgets('disables send while request is in flight', (tester) async {
    final completer = Completer<Result<void>>();
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer((_) => completer.future);
    await _pumpForgot(tester, repo);

    await tester.enterText(
      find.byKey(const Key('forgot-email-field')),
      'student@s.unikl.edu.my',
    );
    await tester.tap(find.text('Send Code'));
    await tester.pump();

    expect(find.text('Sending code…'), findsOneWidget);

    completer.complete(const Right(null));
    await tester.pumpAndSettle();
  });

  testWidgets('Back to Sign In returns to login', (tester) async {
    await _pumpForgot(tester, repo);

    await tester.tap(find.text('Back to Sign In'));
    await tester.pumpAndSettle();

    expect(find.text('LOGIN'), findsOneWidget);
  });

  testWidgets('does not overflow at 3x text scale', (tester) async {
    await _pumpForgot(tester, repo, textScale: 3);

    expect(tester.takeException(), isNull);
    expect(find.text('Forgot Password?'), findsOneWidget);
  });
}
