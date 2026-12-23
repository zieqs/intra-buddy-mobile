import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../../../core/providers/auth_state_provider.dart';
import '../../domain/entities/user.dart';
import '../../../../core/errors/failures.dart';
import '../../../logbook/presentation/logbook_reminder_sync.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final authService = ref.watch(authServiceProvider);
  return AuthRepositoryImpl(AuthRemoteDataSource(authService));
});

final authControllerProvider = AsyncNotifierProvider<AuthController, User?>(
  AuthController.new,
);

class AuthController extends AsyncNotifier<User?> {
  @override
  Future<User?> build() async {
    final authService = ref.watch(authServiceProvider);
    final user = authService.currentUser;
    if (user == null) return null;
    final repo = ref.watch(authRepositoryProvider);
    final result = repo.getCurrentUser();
    return result.fold((_) => null, (user) => user);
  }

  static String mapAuthError(String raw) {
    final message = raw.toLowerCase();

    if (message.contains('already registered') ||
        message.contains('already been registered')) {
      // Keep the response generic so signup cannot be used to enumerate accounts.
      return "We couldn't complete sign up. Try signing in instead, or contact your coordinator if the problem persists.";
    }
    if (message.contains('known to be weak') ||
        message.contains('weak password') ||
        message.contains('pwned') ||
        message.contains('password should be at least') ||
        message.contains('password should contain')) {
      return 'This password is too weak or has appeared in a data breach. Choose a stronger password.';
    }
    if (message.contains('token has expired') ||
        message.contains('invalid token') ||
        message.contains('otp_expired')) {
      return 'That code is invalid or has expired. Request a new code and try again.';
    }
    if (message.contains('different from the old password')) {
      return "Choose a password that's different from your current one.";
    }
    if (message.contains('invalid login credentials') ||
        message.contains('invalid_grant')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (message.contains('email not confirmed')) {
      return 'Please confirm your email before signing in. Check your inbox.';
    }
    if (message.contains('validate email')) {
      return 'Please enter a valid @s.unikl.edu.my email';
    }
    if (message.contains('signups not allowed') ||
        message.contains('signup is disabled')) {
      return 'Registration is currently unavailable. Please contact your coordinator.';
    }
    if (message.contains('captcha')) {
      return "We couldn't verify you're human. Please try again.";
    }
    if (message.contains('only request this after') ||
        message.contains('rate limit') ||
        message.contains('too many requests')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (message.contains('connect') ||
        message.contains('network') ||
        message.contains('internet') ||
        message.contains('socket') ||
        message.contains('host lookup') ||
        message.contains('failed host') ||
        message.contains('timeout')) {
      return 'Unable to connect. Please check your internet and try again.';
    }
    if (message.contains('database error')) {
      return "We couldn't complete sign up. Check your Student ID and email, and "
          'try signing in if you may have registered already. If your details '
          'are correct and this is your first account, contact your coordinator.';
    }
    return 'Something went wrong. Please try again.';
  }

  Future<void> signIn({required String email, required String password}) async {
    state = const AsyncLoading();
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.signIn(email: email, password: password);
    result.fold((failure) {
      final message = failure is AuthFailure
          ? AuthController.mapAuthError(failure.message)
          : failure.message;
      state = AsyncError(AuthFailure(message), StackTrace.current);
    }, (user) => state = AsyncData(user));
  }

  Future<void> signUp({
    required String email,
    required String password,
    required String fullName,
    required String studentId,
    required String phone,
    required int programmeId,
  }) async {
    state = const AsyncLoading();
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.signUp(
      email: email,
      password: password,
      fullName: fullName,
      studentId: studentId,
      phone: phone,
      programmeId: programmeId,
    );
    result.fold((failure) {
      final message = failure is AuthFailure
          ? AuthController.mapAuthError(failure.message)
          : failure.message;
      state = AsyncError(AuthFailure(message), StackTrace.current);
    }, (user) => state = AsyncData(user));
  }

  Future<bool> signOut() async {
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.signOut();
    final failure = result.fold((failure) => failure, (_) => null);
    final locallySignedOut = ref.read(authServiceProvider).currentUser == null;
    if (failure != null && !locallySignedOut) {
      state = AsyncError(failure, StackTrace.current);
      return false;
    }

    state = const AsyncData(null);
    unawaited(
      clearLogbookReminders(
        ref.read(logbookReminderSchedulerProvider),
      ).catchError((Object _) {
        // Reminders are best-effort; sign-out still succeeds.
      }),
    );
    return true;
  }

  /// Keeps the cached header user in sync after a profile edit.
  void setDisplayName(String fullName) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(
      User(
        id: current.id,
        email: current.email,
        fullName: fullName,
        studentId: current.studentId,
        phoneNumber: current.phoneNumber,
        role: current.role,
      ),
    );
  }
}
