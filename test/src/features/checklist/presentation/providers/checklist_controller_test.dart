import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/domain/entities/checklist_item.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/domain/repositories/checklist_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/presentation/providers/checklist_controller.dart';

class _FakeChecklistRepository implements ChecklistRepository {
  _FakeChecklistRepository({required this.items, this.toggleCompleter});

  final List<ChecklistItem> items;
  Completer<Result<ChecklistItem>>? toggleCompleter;

  @override
  Future<Result<List<ChecklistItem>>> loadChecklist() async => Right(items);

  @override
  Future<Result<ChecklistItem>> toggleItem(int checklistId, bool completed) {
    final pending = toggleCompleter;
    if (pending != null) return pending.future;
    return Future.value(
      Right(
        ChecklistItem(
          id: checklistId,
          checklistItemId: 7,
          title: 'Submit INTRA Official Forms',
          isCompleted: completed,
          isRequired: true,
          displayOrder: 0,
        ),
      ),
    );
  }
}

ChecklistItem _item({required bool isCompleted}) => ChecklistItem(
  id: 1,
  checklistItemId: 7,
  title: 'Submit INTRA Official Forms',
  isCompleted: isCompleted,
  isRequired: true,
  completedAt: isCompleted ? DateTime(2026, 10, 30) : null,
  displayOrder: 0,
);

void main() {
  test('undoing a milestone clears its completion time', () async {
    final container = ProviderContainer(
      overrides: [
        authUserIdProvider.overrideWithValue('student-1'),
        checklistRepositoryProvider.overrideWithValue(
          _FakeChecklistRepository(items: [_item(isCompleted: true)]),
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(checklistControllerProvider.future);
    final updated = await container
        .read(checklistControllerProvider.notifier)
        .toggleItem(1, false);

    expect(updated, isTrue);
    final item = container.read(checklistControllerProvider).value!.single;
    expect(item.isCompleted, isFalse);
    expect(item.completedAt, isNull);
  });

  test(
    'updates the checklist immediately and rolls back when the write fails',
    () async {
      final completer = Completer<Result<ChecklistItem>>();
      final container = ProviderContainer(
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          checklistRepositoryProvider.overrideWithValue(
            _FakeChecklistRepository(
              items: [_item(isCompleted: false)],
              toggleCompleter: completer,
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(checklistControllerProvider.future);
      final notifier = container.read(checklistControllerProvider.notifier);
      final result = notifier.toggleItem(1, true);

      expect(
        container
            .read(checklistControllerProvider)
            .requireValue
            .single
            .isCompleted,
        isTrue,
      );

      completer.complete(const Left(ServerFailure('offline')));
      expect(await result, isFalse);

      final state = container.read(checklistControllerProvider);
      expect(state.hasError, isFalse);
      expect(state.requireValue.single.isCompleted, isFalse);
    },
  );
}
