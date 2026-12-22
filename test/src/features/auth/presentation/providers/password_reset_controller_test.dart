import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/services/auth_service.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/repositories/auth_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/password_reset_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_planner.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/logbook_reminder_sync.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

class _MockAuthService extends Mock implements AuthService {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockSupabaseUser extends Mock implements User {}

class _FakeScheduler implements LogbookReminderScheduler {
  List<ReminderWeek>? weeks;

  @override
  Future<void> reschedule(List<ReminderWeek> weeks) async {
    this.weeks = weeks;
  }
}

void main() {
  late _MockAuthService auth;
  late _MockAuthRepository repo;
  late ProviderContainer container;
  late PasswordResetController controller;

  setUp(() async {
    auth = _MockAuthService();
    repo = _MockAuthRepository();
    when(() => auth.currentUser).thenReturn(null);
    when(() => repo.signOut()).thenAnswer((_) async => const Right(null));

    container = ProviderContainer(
      overrides: [
        authServiceProvider.overrideWithValue(auth),
        authRepositoryProvider.overrideWithValue(repo),
        logbookReminderSchedulerProvider.overrideWithValue(_FakeScheduler()),
      ],
    );
    addTearDown(container.dispose);
    container.listen(authControllerProvider, (_, _) {});
    await container.read(authControllerProvider.future);
    controller = container.read(passwordResetControllerProvider.notifier);
  });

  test(
    'sendCode trims email, reports loading, and returns null on success',
    () async {
      final completer = Completer<Result<void>>();
      when(
        () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
      ).thenAnswer((_) => completer.future);

      final future = controller.sendCode(' student@s.unikl.edu.my ');
      expect(
        container.read(passwordResetControllerProvider).sendingCode,
        isTrue,
      );

      completer.complete(const Right(null));
      expect(await future, isNull);
      expect(
        container.read(passwordResetControllerProvider).sendingCode,
        isFalse,
      );
      verify(
        () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
      ).called(1);
    },
  );

  test('sendCode maps rate-limit errors', () async {
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer(
      (_) async => const Left(
        AuthFailure(
          'For security purposes, you can only request this after 42 seconds.',
        ),
      ),
    );

    final result = await controller.sendCode('student@s.unikl.edu.my');

    expect(result, 'Too many attempts. Please wait a moment and try again.');
    expect(
      container.read(passwordResetControllerProvider).sendingCode,
      isFalse,
    );
  });

  test(
    'resetPassword verifies, updates, signs out, and clears state',
    () async {
      when(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => repo.updatePassword(newPassword: 'newPass123'),
      ).thenAnswer((_) async => const Right(null));

      final result = await controller.resetPassword(
        email: ' student@s.unikl.edu.my ',
        code: ' 123456 ',
        newPassword: 'newPass123',
      );

      expect(result, isNull);
      verify(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).called(1);
      verify(() => repo.updatePassword(newPassword: 'newPass123')).called(1);
      verify(() => repo.signOut()).called(1);
      final state = container.read(passwordResetControllerProvider);
      expect(state.sendingCode, isFalse);
      expect(state.resetting, isFalse);
      expect(state.codeVerified, isFalse);
      expect(state.recoveryActive, isFalse);
    },
  );

  test('resetPassword keeps recoveryActive while verifying', () async {
    final completer = Completer<Result<void>>();
    when(
      () => repo.verifyRecoveryCode(
        email: 'student@s.unikl.edu.my',
        code: '123456',
      ),
    ).thenAnswer((_) => completer.future);

    final future = controller.resetPassword(
      email: 'student@s.unikl.edu.my',
      code: '123456',
      newPassword: 'newPass123',
    );
    var state = container.read(passwordResetControllerProvider);
    expect(state.recoveryActive, isTrue);
    expect(state.resetting, isTrue);
    expect(state.codeVerified, isFalse);

    completer.complete(
      const Left(AuthFailure('Token has expired or is invalid')),
    );
    final result = await future;
    expect(
      result,
      'That code is invalid or has expired. Request a new code and try again.',
    );
    state = container.read(passwordResetControllerProvider);
    expect(state.recoveryActive, isFalse);
    expect(state.codeVerified, isFalse);
    expect(state.resetting, isFalse);
    verifyNever(
      () => repo.updatePassword(newPassword: any(named: 'newPassword')),
    );
  });

  test(
    'resetPassword retries update without re-verifying after rejection',
    () async {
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

      final first = await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );
      expect(
        first,
        'This password is too weak or has appeared in a data breach. Choose a stronger password.',
      );
      final afterFailure = container.read(passwordResetControllerProvider);
      expect(afterFailure.codeVerified, isTrue);
      expect(afterFailure.recoveryActive, isTrue);
      expect(afterFailure.resetting, isFalse);

      final second = await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );
      expect(second, isNull);
      verify(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).called(1);
      verify(() => repo.updatePassword(newPassword: 'newPass123')).called(2);
      verify(() => repo.signOut()).called(1);
    },
  );

  test(
    'cancel signs out an active recovery session and clears state',
    () async {
      when(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).thenAnswer((_) async => const Right(null));
      when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
        (_) async => const Left(
          AuthFailure(
            'New password should be different from the old password.',
          ),
        ),
      );
      await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );
      expect(
        container.read(passwordResetControllerProvider).recoveryActive,
        isTrue,
      );

      await controller.cancel();

      verify(() => repo.signOut()).called(1);
      final state = container.read(passwordResetControllerProvider);
      expect(state.sendingCode, isFalse);
      expect(state.resetting, isFalse);
      expect(state.codeVerified, isFalse);
      expect(state.recoveryActive, isFalse);
    },
  );

  test('cancel does not sign out when no recovery session is active', () async {
    await controller.cancel();

    verifyNever(() => repo.signOut());
    final state = container.read(passwordResetControllerProvider);
    expect(state.recoveryActive, isFalse);
  });

  test(
    'cancelling during verification signs out the late session without updating the password',
    () async {
      final verifyCompleter = Completer<Result<void>>();
      when(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).thenAnswer((_) => verifyCompleter.future);
      when(
        () => repo.updatePassword(newPassword: 'newPass123'),
      ).thenAnswer((_) async => const Right(null));

      final resetFuture = controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );
      final cancelFuture = controller.cancel();
      verifyCompleter.complete(const Right(null));
      await resetFuture;
      await cancelFuture;

      verifyNever(
        () => repo.updatePassword(newPassword: any(named: 'newPassword')),
      );
      verify(() => repo.signOut()).called(1);
      final state = container.read(passwordResetControllerProvider);
      expect(state.recoveryActive, isFalse);
      expect(state.resetting, isFalse);
    },
  );

  test(
    'sign-out failure after update keeps recovery active and retries without re-updating',
    () async {
      when(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => repo.updatePassword(newPassword: 'newPass123'),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => repo.signOut(),
      ).thenAnswer((_) async => const Left(ServerFailure('offline')));
      when(() => auth.currentUser).thenReturn(_MockSupabaseUser());

      final first = await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );

      expect(
        first,
        "Your password was updated, but we couldn't sign you out. Check your connection and try again.",
      );
      var state = container.read(passwordResetControllerProvider);
      expect(state.codeVerified, isTrue);
      expect(state.passwordUpdated, isTrue);
      expect(state.recoveryActive, isTrue);
      expect(state.resetting, isFalse);

      when(() => repo.signOut()).thenAnswer((_) async => const Right(null));
      final second = await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );

      expect(second, isNull);
      verify(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).called(1);
      verify(() => repo.updatePassword(newPassword: 'newPass123')).called(1);
      verify(() => repo.signOut()).called(2);
      state = container.read(passwordResetControllerProvider);
      expect(state.recoveryActive, isFalse);
      expect(state.passwordUpdated, isFalse);
      expect(state.codeVerified, isFalse);
    },
  );

  test(
    'cancel sign-out failure keeps the recovery session active and retryable',
    () async {
      when(
        () => repo.verifyRecoveryCode(
          email: 'student@s.unikl.edu.my',
          code: '123456',
        ),
      ).thenAnswer((_) async => const Right(null));
      when(() => repo.updatePassword(newPassword: 'newPass123')).thenAnswer(
        (_) async => const Left(
          AuthFailure(
            'New password should be different from the old password.',
          ),
        ),
      );
      await controller.resetPassword(
        email: 'student@s.unikl.edu.my',
        code: '123456',
        newPassword: 'newPass123',
      );
      when(() => auth.currentUser).thenReturn(_MockSupabaseUser());
      when(
        () => repo.signOut(),
      ).thenAnswer((_) async => const Left(ServerFailure('offline')));

      final error = await controller.cancel();

      expect(
        error,
        "We couldn't sign you out. Check your connection and try again.",
      );
      var state = container.read(passwordResetControllerProvider);
      expect(state.recoveryActive, isTrue);
      expect(state.resetting, isFalse);

      when(() => repo.signOut()).thenAnswer((_) async => const Right(null));
      expect(await controller.cancel(), isNull);
      state = container.read(passwordResetControllerProvider);
      expect(state.recoveryActive, isFalse);
      verify(() => repo.signOut()).called(2);
    },
  );

  test('sendCode refuses to resend after the code is verified', () async {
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
    when(
      () => repo.requestPasswordReset(email: 'student@s.unikl.edu.my'),
    ).thenAnswer((_) async => const Right(null));
    await controller.resetPassword(
      email: 'student@s.unikl.edu.my',
      code: '123456',
      newPassword: 'newPass123',
    );

    final result = await controller.sendCode('student@s.unikl.edu.my');

    expect(
      result,
      'Your code is already verified. Enter your new password or go back to Sign In.',
    );
    verifyNever(() => repo.requestPasswordReset(email: any(named: 'email')));
  });
}
