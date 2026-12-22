import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/services/auth_service.dart';

class AuthRemoteDataSource {
  final AuthService authService;

  AuthRemoteDataSource(this.authService);

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return authService.signInWithEmail(email: email, password: password);
  }

  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
    required String studentId,
    required String phone,
    required int programmeId,
  }) {
    return authService.signUpStudent(
      email: email,
      password: password,
      fullName: fullName,
      studentId: studentId,
      phone: phone,
      programmeId: programmeId,
    );
  }

  Future<void> signOut() {
    return authService.signOut();
  }

  Future<void> requestPasswordReset({required String email}) {
    return authService.requestPasswordReset(email);
  }

  Future<AuthResponse> verifyRecoveryCode({
    required String email,
    required String code,
  }) {
    return authService.verifyRecoveryCode(email: email, code: code);
  }

  Future<UserResponse> updatePassword({required String password}) {
    return authService.updatePassword(password);
  }

  User? get currentUser => authService.currentUser;

  Stream<AuthState> get authStateChanges => authService.authStateChanges;
}
