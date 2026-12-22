import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

class _MockAuthResponse extends Mock implements AuthResponse {}

class _MockUserResponse extends Mock implements UserResponse {}

class _MockSupabaseUser extends Mock implements User {}

void main() {
  late _MockAuthRemoteDataSource dataSource;
  late AuthRepositoryImpl repository;

  setUp(() {
    dataSource = _MockAuthRemoteDataSource();
    repository = AuthRepositoryImpl(dataSource);
  });

  Failure? failureOf(Result<void> result) =>
      result.fold((failure) => failure, (_) => null);

  group('signUp', () {
    test('forwards programmeId to the datasource', () async {
      final response = _MockAuthResponse();
      final user = _MockSupabaseUser();
      when(
        () => dataSource.signUp(
          email: 'student@s.unikl.edu.my',
          password: 'password123',
          fullName: 'John Doe',
          studentId: '01234567890',
          phone: '0123456789',
          programmeId: 11,
        ),
      ).thenAnswer((_) async => response);
      when(() => response.user).thenReturn(user);
      when(() => user.id).thenReturn('student-1');
      when(() => user.email).thenReturn('student@s.unikl.edu.my');
      when(() => user.userMetadata).thenReturn({
        'full_name': 'John Doe',
        'student_id': '01234567890',
        'phone_number': '0123456789',
        'role': 'student',
      });

      final result = await repository.signUp(
        email: 'student@s.unikl.edu.my',
        password: 'password123',
        fullName: 'John Doe',
        studentId: '01234567890',
        phone: '0123456789',
        programmeId: 11,
      );

      expect(result.isRight(), isTrue);
      verify(
        () => dataSource.signUp(
          email: 'student@s.unikl.edu.my',
          password: 'password123',
          fullName: 'John Doe',
          studentId: '01234567890',
          phone: '0123456789',
          programmeId: 11,
        ),
      ).called(1);
    });
  });

  group('requestPasswordReset', () {
    const email = 'student@s.unikl.edu.my';

    test('returns Right(null) and delegates to the datasource', () async {
      when(
        () => dataSource.requestPasswordReset(email: email),
      ).thenAnswer((_) async {});

      final result = await repository.requestPasswordReset(email: email);

      expect(result.isRight(), isTrue);
      verify(() => dataSource.requestPasswordReset(email: email)).called(1);
    });

    test('maps AuthException to AuthFailure', () async {
      when(
        () => dataSource.requestPasswordReset(email: email),
      ).thenThrow(const AuthException('Token has expired or is invalid'));

      final result = await repository.requestPasswordReset(email: email);
      final failure = failureOf(result);

      expect(failure, isA<AuthFailure>());
      expect(failure?.message, 'Token has expired or is invalid');
    });

    test('maps unexpected errors to ServerFailure', () async {
      when(
        () => dataSource.requestPasswordReset(email: email),
      ).thenThrow(Exception('boom'));

      final result = await repository.requestPasswordReset(email: email);
      final failure = failureOf(result);

      expect(failure, isA<ServerFailure>());
      expect(failure?.message, 'Exception: boom');
    });
  });

  group('verifyRecoveryCode', () {
    const email = 'student@s.unikl.edu.my';
    const code = '123456';

    test('returns Right(null) and delegates to the datasource', () async {
      when(
        () => dataSource.verifyRecoveryCode(email: email, code: code),
      ).thenAnswer((_) async => _MockAuthResponse());

      final result = await repository.verifyRecoveryCode(
        email: email,
        code: code,
      );

      expect(result.isRight(), isTrue);
      verify(
        () => dataSource.verifyRecoveryCode(email: email, code: code),
      ).called(1);
    });

    test('maps AuthException to AuthFailure', () async {
      when(
        () => dataSource.verifyRecoveryCode(email: email, code: code),
      ).thenThrow(const AuthException('Token has expired or is invalid'));

      final result = await repository.verifyRecoveryCode(
        email: email,
        code: code,
      );
      final failure = failureOf(result);

      expect(failure, isA<AuthFailure>());
      expect(failure?.message, 'Token has expired or is invalid');
    });

    test('maps unexpected errors to ServerFailure', () async {
      when(
        () => dataSource.verifyRecoveryCode(email: email, code: code),
      ).thenThrow(Exception('boom'));

      final result = await repository.verifyRecoveryCode(
        email: email,
        code: code,
      );
      final failure = failureOf(result);

      expect(failure, isA<ServerFailure>());
      expect(failure?.message, 'Exception: boom');
    });
  });

  group('updatePassword', () {
    const newPassword = 'newPass123';

    test('returns Right(null) and delegates to the datasource', () async {
      when(
        () => dataSource.updatePassword(password: newPassword),
      ).thenAnswer((_) async => _MockUserResponse());

      final result = await repository.updatePassword(newPassword: newPassword);

      expect(result.isRight(), isTrue);
      verify(() => dataSource.updatePassword(password: newPassword)).called(1);
    });

    test('maps AuthException to AuthFailure', () async {
      when(() => dataSource.updatePassword(password: newPassword)).thenThrow(
        const AuthException(
          'New password should be different from the old password.',
        ),
      );

      final result = await repository.updatePassword(newPassword: newPassword);
      final failure = failureOf(result);

      expect(failure, isA<AuthFailure>());
      expect(
        failure?.message,
        'New password should be different from the old password.',
      );
    });

    test('maps unexpected errors to ServerFailure', () async {
      when(
        () => dataSource.updatePassword(password: newPassword),
      ).thenThrow(Exception('boom'));

      final result = await repository.updatePassword(newPassword: newPassword);
      final failure = failureOf(result);

      expect(failure, isA<ServerFailure>());
      expect(failure?.message, 'Exception: boom');
    });
  });
}
