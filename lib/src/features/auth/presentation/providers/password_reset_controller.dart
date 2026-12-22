import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_controller.dart';

class PasswordResetState {
  final bool sendingCode;
  final bool resetting;
  final bool codeVerified;
  final bool passwordUpdated;
  final bool recoveryActive;

  const PasswordResetState({
    this.sendingCode = false,
    this.resetting = false,
    this.codeVerified = false,
    this.passwordUpdated = false,
    this.recoveryActive = false,
  });

  PasswordResetState copyWith({
    bool? sendingCode,
    bool? resetting,
    bool? codeVerified,
    bool? passwordUpdated,
    bool? recoveryActive,
  }) {
    return PasswordResetState(
      sendingCode: sendingCode ?? this.sendingCode,
      resetting: resetting ?? this.resetting,
      codeVerified: codeVerified ?? this.codeVerified,
      passwordUpdated: passwordUpdated ?? this.passwordUpdated,
      recoveryActive: recoveryActive ?? this.recoveryActive,
    );
  }
}

final passwordResetControllerProvider =
    NotifierProvider<PasswordResetController, PasswordResetState>(
      PasswordResetController.new,
    );

class PasswordResetController extends Notifier<PasswordResetState> {
  static const signOutAfterUpdateFailedMessage =
      "Your password was updated, but we couldn't sign you out. Check your connection and try again.";
  static const cancelSignOutFailedMessage =
      "We couldn't sign you out. Check your connection and try again.";

  int _generation = 0;
  Future<String?>? _activeReset;

  @override
  PasswordResetState build() => const PasswordResetState();

  Future<String?> sendCode(String email) async {
    if (state.codeVerified || state.passwordUpdated) {
      return 'Your code is already verified. Enter your new password or go back to Sign In.';
    }
    final trimmed = email.trim();
    state = state.copyWith(sendingCode: true);
    final result = await ref
        .read(authRepositoryProvider)
        .requestPasswordReset(email: trimmed);
    state = state.copyWith(sendingCode: false);
    return result.fold(
      (failure) => AuthController.mapAuthError(failure.message),
      (_) => null,
    );
  }

  Future<String?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) {
    if (state.resetting) return Future.value(null);
    final generation = ++_generation;
    final future = _runResetPassword(
      generation: generation,
      email: email,
      code: code,
      newPassword: newPassword,
    );
    _activeReset = future;
    unawaited(
      future.then((_) {
        if (identical(_activeReset, future)) _activeReset = null;
      }),
    );
    return future;
  }

  Future<String?> _runResetPassword({
    required int generation,
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final repo = ref.read(authRepositoryProvider);

    if (!state.codeVerified && !state.passwordUpdated) {
      state = state.copyWith(resetting: true, recoveryActive: true);
      final verify = await repo.verifyRecoveryCode(
        email: email.trim(),
        code: code.trim(),
      );
      if (generation != _generation) {
        if (verify.isRight()) {
          final signedOut = await _signOut();
          if (!signedOut) return null;
        }
        state = const PasswordResetState();
        return null;
      }
      final verifyError = verify.fold(
        (failure) => AuthController.mapAuthError(failure.message),
        (_) => null,
      );
      if (verifyError != null) {
        state = state.copyWith(resetting: false, recoveryActive: false);
        return verifyError;
      }
      state = state.copyWith(codeVerified: true);
    } else {
      state = state.copyWith(resetting: true);
    }

    if (!state.passwordUpdated) {
      final update = await repo.updatePassword(newPassword: newPassword);
      if (generation != _generation) {
        final signedOut = await _signOut();
        if (signedOut) {
          state = const PasswordResetState();
        }
        return null;
      }
      final updateError = update.fold(
        (failure) => AuthController.mapAuthError(failure.message),
        (_) => null,
      );
      if (updateError != null) {
        state = state.copyWith(resetting: false);
        return updateError;
      }
      state = state.copyWith(passwordUpdated: true);
    }

    final signedOut = await _signOut();
    if (generation != _generation) {
      if (signedOut) {
        state = const PasswordResetState();
      }
      return null;
    }
    if (!signedOut) {
      state = state.copyWith(resetting: false);
      return signOutAfterUpdateFailedMessage;
    }
    state = const PasswordResetState();
    return null;
  }

  Future<String?> cancel() async {
    _generation++;
    final active = _activeReset;
    if (active != null) {
      await active;
    }
    if (state.recoveryActive) {
      final signedOut = await _signOut();
      if (!signedOut) {
        state = state.copyWith(resetting: false);
        return cancelSignOutFailedMessage;
      }
    }
    state = const PasswordResetState();
    return null;
  }

  void clear() {
    _generation++;
    state = const PasswordResetState();
  }

  Future<bool> _signOut() {
    return ref.read(authControllerProvider.notifier).signOut();
  }
}
