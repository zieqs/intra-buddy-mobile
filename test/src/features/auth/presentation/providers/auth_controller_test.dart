import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/entities/user.dart'
    as app;
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_planner.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_sync.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _MockAuthService extends Mock implements AuthService {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockSupabaseUser extends Mock implements supabase.User {}

class _FakeScheduler implements LogbookReminderScheduler {
  List<ReminderWeek>? weeks;

  @override
  Future<void> reschedule(List<ReminderWeek> weeks) async {
    this.weeks = weeks;
  }
}

void main() {
  group('mapAuthError', () {
    test(
      'maps "User already registered" without confirming the account exists',
      () {
        final result = AuthController.mapAuthError('User already registered');
        expect(
          result,
          "We couldn't complete sign up. Try signing in instead, or contact your coordinator if the problem persists.",
        );
        expect(result.toLowerCase(), isNot(contains('already exists')));
      },
    );

    test('maps leaked/weak password rejection to a specific message', () {
      for (final raw in [
        'Password is known to be weak and easy to guess, please pick a stronger password.',
        'Weak password: pwned',
        'Password should be at least 8 characters',
        'Password should contain at least one character of each: abcdefghijklmnopqrstuvwxyz, ABCDEFGHIJKLMNOPQRSTUVWXYZ, 0123456789.',
      ]) {
        expect(
          AuthController.mapAuthError(raw),
          'This password is too weak or has appeared in a data breach. Choose a stronger password.',
          reason: raw,
        );
      }
    });

    test('maps disabled signups to a specific message', () {
      expect(
        AuthController.mapAuthError('Signups not allowed for this instance'),
        'Registration is currently unavailable. Please contact your coordinator.',
      );
    });

    test('maps database signup errors to actionable guidance', () {
      expect(
        AuthController.mapAuthError('Database error saving new user'),
        "We couldn't complete sign up. Check your Student ID and email, and "
        'try signing in if you may have registered already. If your details '
        'are correct and this is your first account, contact your coordinator.',
      );
    });

    test('maps a captcha rejection to a specific message', () {
      expect(
        AuthController.mapAuthError(
          'captcha protection: request disallowed (no captcha token)',
        ),
        "We couldn't verify you're human. Please try again.",
      );
    });

    test('maps "Unable to validate email" to friendly message', () {
      final result = AuthController.mapAuthError('Unable to validate email');
      expect(result, 'Please enter a valid @s.unikl.edu.my email');
    });

    test('maps wrong credentials to a specific message', () {
      final result = AuthController.mapAuthError('Invalid login credentials');
      expect(result, 'Incorrect email or password. Please try again.');
    });

    test('maps an unconfirmed email to a specific message', () {
      final result = AuthController.mapAuthError('Email not confirmed');
      expect(
        result,
        'Please confirm your email before signing in. Check your inbox.',
      );
    });

    test('maps auth rate limiting to a specific message', () {
      final result = AuthController.mapAuthError(
        'For security purposes, you can only request this after 42 seconds.',
      );
      expect(result, 'Too many attempts. Please wait a moment and try again.');
    });

    test('maps expired/invalid recovery codes', () {
      for (final raw in [
        'Token has expired or is invalid',
        'Invalid token',
        'otp_expired',
      ]) {
        expect(
          AuthController.mapAuthError(raw),
          'That code is invalid or has expired. Request a new code and try again.',
          reason: raw,
        );
      }
    });

    test('maps same-password rejection', () {
      expect(
        AuthController.mapAuthError(
          'New password should be different from the old password.',
        ),
        "Choose a password that's different from your current one.",
      );
    });

    test('is case-insensitive', () {
      final result = AuthController.mapAuthError('EMAIL NOT CONFIRMED');
      expect(
        result,
        'Please confirm your email before signing in. Check your inbox.',
      );
    });

    test('maps a socket failure to a connectivity message', () {
      final result = AuthController.mapAuthError(
        "SocketException: Failed host lookup: 'project.supabase.co' "
        '(OS Error: No address associated with hostname, errno = 7)',
      );
      expect(
        result,
        'Unable to connect. Please check your internet and try again.',
      );
    });

    test('passes through unknown errors', () {
      final result = AuthController.mapAuthError('Some unknown error');
      expect(result, 'Something went wrong. Please try again.');
    });
  });

  test('signing out clears pending logbook reminders', () async {
    final auth = _MockAuthService();
    when(() => auth.currentUser).thenReturn(null);
    final repo = _MockAuthRepository();
    when(() => repo.signOut()).thenAnswer((_) async => const Right(null));
    final scheduler = _FakeScheduler();

    final container = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authRepositoryProvider.overrideWithValue(repo),
        logbookReminderSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authControllerProvider, (_, _) {});
    await container.read(authControllerProvider.future);

    final signedOut = await container
        .read(authControllerProvider.notifier)
        .signOut();
    await Future<void>.delayed(Duration.zero);

    expect(signedOut, isTrue);
    expect(scheduler.weeks, isEmpty);
  });

  test('failed sign-out reports false and keeps reminders', () async {
    final auth = _MockAuthService();
    when(() => auth.currentUser).thenReturn(null);
    final repo = _MockAuthRepository();
    when(
      () => repo.signOut(),
    ).thenAnswer((_) async => const Left(ServerFailure('offline')));
    final scheduler = _FakeScheduler()
      ..weeks = [
        ReminderWeek(
          weekNumber: 1,
          endDate: DateTime(2026, 11, 8),
          isSubmitted: false,
        ),
      ];

    final container = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authRepositoryProvider.overrideWithValue(repo),
        logbookReminderSchedulerProvider.overrideWithValue(scheduler),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authControllerProvider, (_, _) {});
    await container.read(authControllerProvider.future);
    when(() => auth.currentUser).thenReturn(_MockSupabaseUser());

    final signedOut = await container
        .read(authControllerProvider.notifier)
        .signOut();
    await Future<void>.delayed(Duration.zero);

    expect(signedOut, isFalse);
    expect(scheduler.weeks, isNotEmpty);
  });

  test(
    'clears reminders when the local session is already gone after a failed sign-out',
    () async {
      final auth = _MockAuthService();
      when(() => auth.currentUser).thenReturn(null);
      final repo = _MockAuthRepository();
      when(
        () => repo.signOut(),
      ).thenAnswer((_) async => const Left(ServerFailure('offline')));
      final scheduler = _FakeScheduler()
        ..weeks = [
          ReminderWeek(
            weekNumber: 1,
            endDate: DateTime(2026, 11, 8),
            isSubmitted: false,
          ),
        ];

      final container = ProviderContainer(
        overrides: [
          authServiceProvider.overrideWithValue(auth),
          authRepositoryProvider.overrideWithValue(repo),
          logbookReminderSchedulerProvider.overrideWithValue(scheduler),
        ],
      );
      addTearDown(container.dispose);
      container.listen(authControllerProvider, (_, _) {});
      await container.read(authControllerProvider.future);

      final signedOut = await container
          .read(authControllerProvider.notifier)
          .signOut();
      await Future<void>.delayed(Duration.zero);

      expect(signedOut, isTrue);
      expect(scheduler.weeks, isEmpty);
      expect(container.read(authControllerProvider).hasError, isFalse);
      expect(container.read(authControllerProvider).value, isNull);
    },
  );

  test('signUp forwards the programme id to the repository', () async {
    final auth = _MockAuthService();
    when(() => auth.currentUser).thenReturn(null);
    final repo = _MockAuthRepository();
    when(
      () => repo.signUp(
        email: 'student@s.unikl.edu.my',
        password: 'password123',
        fullName: 'John Doe',
        studentId: '01234567890',
        phone: '0123456789',
        programmeId: 11,
      ),
    ).thenAnswer(
      (_) async => const Right(
        app.User(
          id: 'student-1',
          email: 'student@s.unikl.edu.my',
          fullName: 'John Doe',
        ),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authControllerProvider, (_, _) {});
    await container.read(authControllerProvider.future);

    await container
        .read(authControllerProvider.notifier)
        .signUp(
          email: 'student@s.unikl.edu.my',
          password: 'password123',
          fullName: 'John Doe',
          studentId: '01234567890',
          phone: '0123456789',
          programmeId: 11,
        );

    expect(container.read(authControllerProvider).value?.id, 'student-1');
    verify(
      () => repo.signUp(
        email: 'student@s.unikl.edu.my',
        password: 'password123',
        fullName: 'John Doe',
        studentId: '01234567890',
        phone: '0123456789',
        programmeId: 11,
      ),
    ).called(1);
  });

  test('setDisplayName updates the cached header user', () async {
    final auth = _MockAuthService();
    final supabaseUser = _MockSupabaseUser();
    when(() => supabaseUser.id).thenReturn('student-1');
    when(() => auth.currentUser).thenReturn(supabaseUser);
    final repo = _MockAuthRepository();
    when(() => repo.getCurrentUser()).thenReturn(
      const Right(
        app.User(
          id: 'student-1',
          email: 'student@s.unikl.edu.my',
          fullName: 'Old Name',
        ),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    await container.read(authControllerProvider.future);

    container.read(authControllerProvider.notifier).setDisplayName('New Name');

    expect(container.read(authControllerProvider).value?.fullName, 'New Name');
  });
}
