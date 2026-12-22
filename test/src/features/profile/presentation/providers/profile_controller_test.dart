import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/domain/entities/student_profile.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/domain/repositories/profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/presentation/providers/profile_controller.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';

final _testUserProvider = NotifierProvider<_TestUserNotifier, String?>(
  _TestUserNotifier.new,
);

class _TestUserNotifier extends Notifier<String?> {
  @override
  String? build() => 'student-1';

  void setUser(String? id) => state = id;
}

class _FakeProfileRepository implements ProfileRepository {
  bool failWrites = false;
  bool failLoads = false;
  int loadCalls = 0;
  Completer<void>? loadGate;
  Completer<void>? writeGate;

  StudentProfile profile = const StudentProfile(
    id: 'u1',
    email: 'student@s.unikl.edu.my',
    fullName: 'Original Name',
    phoneNumber: '0123456789',
  );

  @override
  Future<Result<StudentProfile>> loadProfile() async {
    loadCalls++;
    final snapshot = profile;
    final gate = loadGate;
    if (gate != null) await gate.future;
    if (failLoads) return const Left(ServerFailure('offline'));
    return Right(snapshot);
  }

  @override
  Future<Result<StudentProfile>> updateProfile({
    required String fullName,
    String? phoneNumber,
  }) async {
    final gate = writeGate;
    if (gate != null) await gate.future;
    if (failWrites) return const Left(ServerFailure('offline'));
    profile = StudentProfile(
      id: profile.id,
      email: profile.email,
      fullName: fullName,
      phoneNumber: phoneNumber,
    );
    return Right(profile);
  }
}

void main() {
  late _FakeProfileRepository repo;
  late ProviderContainer container;

  setUp(() async {
    repo = _FakeProfileRepository();
    container = ProviderContainer(
      overrides: [
        profileRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWithValue('student-1'),
      ],
    );
    addTearDown(container.dispose);
    await container.read(profileControllerProvider.future);
  });

  test('updateProfile reports success', () async {
    final saved = await container
        .read(profileControllerProvider.notifier)
        .updateProfile(fullName: 'New Name');

    expect(saved, isTrue);
    expect(
      container.read(profileControllerProvider).value?.fullName,
      'New Name',
    );
  });

  test('updateProfile reports failure so the form stays open', () async {
    repo.failWrites = true;

    final saved = await container
        .read(profileControllerProvider.notifier)
        .updateProfile(fullName: 'New Name');

    expect(saved, isFalse);
    // A failed save must not replace the loaded profile with an error screen.
    expect(container.read(profileControllerProvider).hasError, isFalse);
    expect(
      container.read(profileControllerProvider).value?.fullName,
      'Original Name',
    );
  });

  test('refresh reports failure and keeps the loaded profile', () async {
    repo.failLoads = true;

    final refreshed = await container
        .read(profileControllerProvider.notifier)
        .refresh();

    expect(refreshed, isFalse);
    expect(container.read(profileControllerProvider).hasError, isFalse);
    expect(
      container.read(profileControllerProvider).value?.fullName,
      'Original Name',
    );
  });

  test('a late refresh does not overwrite the new account profile', () async {
    final scoped = ProviderContainer(
      overrides: [
        profileRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWith((ref) => ref.watch(_testUserProvider)),
      ],
    );
    addTearDown(scoped.dispose);
    scoped.listen(profileControllerProvider, (_, _) {});
    await scoped.read(profileControllerProvider.future);

    final gate = Completer<void>();
    repo.loadGate = gate;
    final pending = scoped.read(profileControllerProvider.notifier).refresh();
    repo.loadGate = null;
    repo.profile = const StudentProfile(
      id: 'u2',
      email: 'second@s.unikl.edu.my',
      fullName: 'Second Student',
    );
    scoped.read(_testUserProvider.notifier).setUser('student-2');
    await scoped.read(profileControllerProvider.future);
    expect(
      scoped.read(profileControllerProvider).value?.fullName,
      'Second Student',
    );

    gate.complete();
    await pending;
    await scoped.pump();

    expect(
      scoped.read(profileControllerProvider).value?.fullName,
      'Second Student',
    );
  });

  test('a late save does not overwrite the new account profile', () async {
    final scoped = ProviderContainer(
      overrides: [
        profileRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWith((ref) => ref.watch(_testUserProvider)),
      ],
    );
    addTearDown(scoped.dispose);
    scoped.listen(profileControllerProvider, (_, _) {});
    await scoped.read(profileControllerProvider.future);

    final gate = Completer<void>();
    repo.writeGate = gate;
    final pending = scoped
        .read(profileControllerProvider.notifier)
        .updateProfile(fullName: 'Old Account Name');
    repo.writeGate = null;
    repo.profile = const StudentProfile(
      id: 'u2',
      email: 'second@s.unikl.edu.my',
      fullName: 'Second Student',
    );
    scoped.read(_testUserProvider.notifier).setUser('student-2');
    await scoped.read(profileControllerProvider.future);

    gate.complete();
    await pending;
    await scoped.pump();

    expect(
      scoped.read(profileControllerProvider).value?.fullName,
      'Second Student',
    );
  });
}
