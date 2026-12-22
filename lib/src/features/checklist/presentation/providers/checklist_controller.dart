import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/checklist_item.dart';
import '../../domain/repositories/checklist_repository.dart';
import '../../data/datasources/checklist_remote_datasource.dart';
import '../../data/repositories/checklist_repository_impl.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/providers/auth_state_provider.dart';
import '../../../../core/providers/dashboard_refresh_provider.dart';
import '../../../../core/providers/tab_index_provider.dart';
import '../../../enrollment/presentation/providers/enrollment_provider.dart';

final checklistRepositoryProvider = Provider<ChecklistRepository>((ref) {
  final authService = ref.watch(authServiceProvider);
  final supabase = ref.watch(supabaseClientProvider);
  final enrollmentRepository = ref.watch(enrollmentRepositoryProvider);
  return ChecklistRepositoryImpl(
    ChecklistRemoteDataSource(authService, supabase, enrollmentRepository),
  );
});

final checklistControllerProvider =
    AsyncNotifierProvider<ChecklistController, List<ChecklistItem>>(
      ChecklistController.new,
    );

class ChecklistController extends AsyncNotifier<List<ChecklistItem>> {
  final Map<int, int> _itemOps = {};

  @override
  Future<List<ChecklistItem>> build() async {
    ref.watch(currentTabIndexProvider);
    if (ref.watch(authUserIdProvider) == null) return const [];
    final repo = ref.watch(checklistRepositoryProvider);
    final result = await repo.loadChecklist();
    return result.fold((failure) => throw failure, (items) => items);
  }

  Future<bool> toggleItem(int checklistId, bool completed) async {
    final userId = ref.read(authUserIdProvider);
    final repo = ref.read(checklistRepositoryProvider);
    final current = [...state.value ?? <ChecklistItem>[]];
    final index = current.indexWhere((i) => i.id == checklistId);
    if (index == -1) return false;

    final opToken = (_itemOps[checklistId] ?? 0) + 1;
    _itemOps[checklistId] = opToken;
    final original = current[index];
    current[index] = ChecklistItem(
      id: original.id,
      checklistItemId: original.checklistItemId,
      title: original.title,
      description: original.description,
      isCompleted: completed,
      isRequired: original.isRequired,
      completedAt: completed ? DateTime.now() : null,
      phase: original.phase,
      dueDate: original.dueDate,
      displayOrder: original.displayOrder,
    );
    state = AsyncData(current);

    final result = await repo.toggleItem(checklistId, completed);
    final sameAccount = ref.mounted && ref.read(authUserIdProvider) == userId;
    return result.fold(
      (_) {
        if (!sameAccount || _itemOps[checklistId] != opToken) return false;
        final latest = [...state.value ?? const <ChecklistItem>[]];
        final rollbackIndex = latest.indexWhere((i) => i.id == checklistId);
        if (rollbackIndex != -1) {
          latest[rollbackIndex] = original;
          state = AsyncData(latest);
        }
        return false;
      },
      (_) {
        if (sameAccount) {
          ref.read(dashboardRefreshProvider.notifier).trigger();
        }
        return true;
      },
    );
  }
}
