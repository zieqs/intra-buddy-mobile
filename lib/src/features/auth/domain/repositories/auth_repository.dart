import '../entities/user.dart';
import '../../../../core/errors/failures.dart';

abstract class AuthRepository {
  Future<Result<User>> signIn({
    required String email,
    required String password,
  });

  Future<Result<User>> signUp({
    required String email,
    required String password,
    required String fullName,
    required String studentId,
    required String phone,
    required int programmeId,
  });

  Future<Result<void>> signOut();

  Future<Result<void>> requestPasswordReset({required String email});

  Future<Result<void>> verifyRecoveryCode({
    required String email,
    required String code,
  });

  Future<Result<void>> updatePassword({required String newPassword});

  Result<User> getCurrentUser();

  Stream<User?> authStateChanges();
}
