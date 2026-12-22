import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/logbook_week.dart';
import '../../domain/repositories/logbook_repository.dart';
import '../../data/datasources/logbook_remote_datasource.dart';
import '../../data/repositories/logbook_repository_impl.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/providers/auth_state_provider.dart';
import '../../../../core/providers/dashboard_refresh_provider.dart';
import '../../../enrollment/presentation/providers/enrollment_provider.dart';

final logbookRepositoryProvider = Provider<LogbookRepository>((ref) {
  final authService = ref.watch(authServiceProvider);
  final supabase = ref.watch(supabaseClientProvider);
  final enrollmentRepository = ref.watch(enrollmentRepositoryProvider);
  return LogbookRepositoryImpl(
    LogbookRemoteDataSource(authService, supabase, enrollmentRepository),
  );
});

final logbookControllerProvider =
    AsyncNotifierProvider<LogbookController, List<LogbookWeek>>(
      LogbookController.new,
    );

class LogbookController extends AsyncNotifier<List<LogbookWeek>> {
  int _stateEpoch = 0;
  int _refreshSeq = 0;
  final Map<int, int> _itemOps = {};

  @override
  Future<List<LogbookWeek>> build() async {
    if (ref.watch(authUserIdProvider) == null) return const [];
    final repo = ref.watch(logbookRepositoryProvider);
    final result = await repo.loadWeeks();
    return result.fold((failure) => throw failure, (weeks) => weeks);
  }

  /// Reloads the weeks without replacing already-loaded data on failure.
  Future<bool> refresh() async {
    final userId = ref.read(authUserIdProvider);
    final epoch = _stateEpoch;
    final seq = ++_refreshSeq;
    final repo = ref.read(logbookRepositoryProvider);
    final result = await repo.loadWeeks();
    if (!ref.mounted ||
        ref.read(authUserIdProvider) != userId ||
        seq != _refreshSeq ||
        epoch != _stateEpoch) {
      return false;
    }
    return result.fold((_) => false, (weeks) {
      state = AsyncData(weeks);
      return true;
    });
  }

  Future<bool> toggleSubmitted(int id, bool submitted) async {
    final current = state.value;
    if (current == null) return false;

    final index = current.indexWhere((week) => week.id == id);
    if (index == -1) return false;
    if (current[index].isSubmitted == submitted) return true;

    final userId = ref.read(authUserIdProvider);
    final opToken = (_itemOps[id] ?? 0) + 1;
    _itemOps[id] = opToken;
    _stateEpoch++;
    final target = current[index];
    final optimistic = [...current];
    optimistic[index] = LogbookWeek(
      id: target.id,
      weekNumber: target.weekNumber,
      weekEndDate: target.weekEndDate,
      isSubmitted: submitted,
      submittedAt: submitted ? DateTime.now() : null,
    );
    state = AsyncData(optimistic);

    final repo = ref.read(logbookRepositoryProvider);
    final result = await repo.toggleSubmitted(id, submitted);
    final sameAccount = ref.mounted && ref.read(authUserIdProvider) == userId;
    return result.fold(
      (_) {
        if (sameAccount && _itemOps[id] == opToken) {
          final latest = [...state.value ?? current];
          final rollbackIndex = latest.indexWhere((week) => week.id == id);
          if (rollbackIndex != -1) {
            latest[rollbackIndex] = target;
            state = AsyncData(latest);
          }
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
