import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'auth_controller.dart';

class PasswordResetState {
  final bool sendingCode;
  final bool resetting;
  final bool codeVerified;
  final bool recoveryActive;

  const PasswordResetState({
    this.sendingCode = false,
    this.resetting = false,
    this.codeVerified = false,
    this.recoveryActive = false,
  });

  PasswordResetState copyWith({
    bool? sendingCode,
    bool? resetting,
    bool? codeVerified,
    bool? recoveryActive,
  }) {
    return PasswordResetState(
      sendingCode: sendingCode ?? this.sendingCode,
      resetting: resetting ?? this.resetting,
      codeVerified: codeVerified ?? this.codeVerified,
      recoveryActive: recoveryActive ?? this.recoveryActive,
    );
  }
}

final passwordResetControllerProvider =
    NotifierProvider<PasswordResetController, PasswordResetState>(
      PasswordResetController.new,
    );

class PasswordResetController extends Notifier<PasswordResetState> {
  @override
  PasswordResetState build() => const PasswordResetState();

  Future<String?> sendCode(String email) async {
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
  }) async {
    final repo = ref.read(authRepositoryProvider);

    if (!state.codeVerified) {
      state = state.copyWith(resetting: true, recoveryActive: true);
      final verify = await repo.verifyRecoveryCode(
        email: email.trim(),
        code: code.trim(),
      );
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

    final update = await repo.updatePassword(newPassword: newPassword);
    final updateError = update.fold(
      (failure) => AuthController.mapAuthError(failure.message),
      (_) => null,
    );
    if (updateError != null) {
      state = state.copyWith(resetting: false);
      return updateError;
    }

    await ref.read(authControllerProvider.notifier).signOut();
    state = const PasswordResetState();
    return null;
  }

  Future<void> cancel() async {
    if (state.recoveryActive) {
      await ref.read(authControllerProvider.notifier).signOut();
    }
    state = const PasswordResetState();
  }

  void clear() {
    state = const PasswordResetState();
  }
}
