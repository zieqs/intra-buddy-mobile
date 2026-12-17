import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/entities/logbook_week.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/repositories/logbook_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/providers/logbook_controller.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';

final _testUserProvider = NotifierProvider<_TestUserNotifier, String?>(
  _TestUserNotifier.new,
);

class _TestUserNotifier extends Notifier<String?> {
  @override
  String? build() => 'student-1';

  void setUser(String? id) => state = id;
}

class _FakeLogbookRepository implements LogbookRepository {
  _FakeLogbookRepository(this.items);

  List<LogbookWeek> items;
  bool failWrites = false;
  int loadCalls = 0;
  final List<(int, bool)> calls = [];
  Completer<void>? loadGate;
  Completer<void>? toggleGate;

  @override
  Future<Result<List<LogbookWeek>>> loadWeeks() async {
    loadCalls++;
    final snapshot = items;
    final gate = loadGate;
    if (gate != null) await gate.future;
    return Right(snapshot);
  }

  @override
  Future<Result<List<LogbookWeek>>> loadExistingWeeks() async => Right(items);

  @override
  Future<Result<LogbookWeek>> toggleSubmitted(int id, bool submitted) async {
    calls.add((id, submitted));
    final gate = toggleGate;
    if (gate != null) await gate.future;
    if (failWrites) return const Left(ServerFailure('offline'));

    final index = items.indexWhere((week) => week.id == id);
    final current = items[index];
    final updated = LogbookWeek(
      id: current.id,
      weekNumber: current.weekNumber,
      weekEndDate: current.weekEndDate,
      isSubmitted: submitted,
      submittedAt: submitted ? DateTime(2026, 10, 29) : null,
    );
    items = [...items]..[index] = updated;
    return Right(updated);
  }
}

LogbookWeek _week(int id, {bool submitted = false}) => LogbookWeek(
  id: id,
  weekNumber: id,
  weekEndDate: DateTime(2026, 9, 27).add(Duration(days: 7 * id)),
  isSubmitted: submitted,
);

void main() {
  late _FakeLogbookRepository repo;
  late ProviderContainer container;

  setUp(() async {
    repo = _FakeLogbookRepository([_week(1), _week(2, submitted: true)]);
    container = ProviderContainer(
      overrides: [
        logbookRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWithValue('student-1'),
      ],
    );
    addTearDown(container.dispose);
    await container.read(logbookControllerProvider.future);
  });

  test('marks a week as submitted', () async {
    final updated = await container
        .read(logbookControllerProvider.notifier)
        .toggleSubmitted(1, true);

    expect(updated, isTrue);
    expect(repo.calls, [(1, true)]);
    expect(
      container
          .read(logbookControllerProvider)
          .requireValue
          .firstWhere((w) => w.id == 1)
          .isSubmitted,
      isTrue,
    );
  });

  test('can undo a submission', () async {
    final updated = await container
        .read(logbookControllerProvider.notifier)
        .toggleSubmitted(2, false);

    expect(updated, isTrue);
    expect(
      container
          .read(logbookControllerProvider)
          .requireValue
          .firstWhere((w) => w.id == 2)
          .isSubmitted,
      isFalse,
    );
  });

  test(
    'rolls back and reports failure instead of replacing the list',
    () async {
      repo.failWrites = true;

      final updated = await container
          .read(logbookControllerProvider.notifier)
          .toggleSubmitted(1, true);

      expect(updated, isFalse);
      expect(container.read(logbookControllerProvider).hasError, isFalse);
      expect(
        container
            .read(logbookControllerProvider)
            .requireValue
            .firstWhere((w) => w.id == 1)
            .isSubmitted,
        isFalse,
      );
    },
  );

  test('does nothing when the week is already in that state', () async {
    final updated = await container
        .read(logbookControllerProvider.notifier)
        .toggleSubmitted(2, true);

    expect(updated, isTrue);
    expect(repo.calls, isEmpty);
  });

  test(
    'a failed toggle rollback keeps weeks changed by a concurrent refresh',
    () async {
      repo.items = [_week(1), _week(2)];
      container.invalidate(logbookControllerProvider);
      await container.read(logbookControllerProvider.future);

      final gate = Completer<void>();
      repo.toggleGate = gate;
      repo.failWrites = true;
      final pending = container
          .read(logbookControllerProvider.notifier)
          .toggleSubmitted(1, true);
      repo.toggleGate = null;
      repo.items = [_week(1), _week(2, submitted: true)];
      expect(
        await container.read(logbookControllerProvider.notifier).refresh(),
        isTrue,
      );

      gate.complete();
      expect(await pending, isFalse);

      final weeks = container.read(logbookControllerProvider).requireValue;
      expect(weeks.firstWhere((w) => w.id == 1).isSubmitted, isFalse);
      expect(weeks.firstWhere((w) => w.id == 2).isSubmitted, isTrue);
    },
  );

  test('ignores a late refresh that started before a toggle', () async {
    repo.items = [_week(1)];
    container.invalidate(logbookControllerProvider);
    await container.read(logbookControllerProvider.future);

    final gate = Completer<void>();
    repo.loadGate = gate;
    final pendingRefresh = container
        .read(logbookControllerProvider.notifier)
        .refresh();
    repo.loadGate = null;
    expect(
      await container
          .read(logbookControllerProvider.notifier)
          .toggleSubmitted(1, true),
      isTrue,
    );

    gate.complete();
    expect(await pendingRefresh, isFalse);
    expect(
      container.read(logbookControllerProvider).requireValue.single.isSubmitted,
      isTrue,
    );
  });

  test('a late refresh does not overwrite the new account weeks', () async {
    final scoped = ProviderContainer(
      overrides: [
        logbookRepositoryProvider.overrideWithValue(repo),
        authUserIdProvider.overrideWith((ref) => ref.watch(_testUserProvider)),
      ],
    );
    addTearDown(scoped.dispose);
    scoped.listen(logbookControllerProvider, (_, _) {});
    await scoped.read(logbookControllerProvider.future);

    final gate = Completer<void>();
    repo.loadGate = gate;
    final pending = scoped.read(logbookControllerProvider.notifier).refresh();
    repo.loadGate = null;
    repo.items = [_week(9, submitted: true)];
    scoped.read(_testUserProvider.notifier).setUser('student-2');
    await scoped.pump();
    await scoped.pump();
    expect(scoped.read(logbookControllerProvider).requireValue.single.id, 9);

    gate.complete();
    await pending;
    await scoped.pump();

    expect(scoped.read(logbookControllerProvider).requireValue.single.id, 9);
  });
}
