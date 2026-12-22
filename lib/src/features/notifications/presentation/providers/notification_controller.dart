import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/app_notification.dart';
import '../../domain/repositories/notification_repository.dart';
import '../../data/datasources/notification_remote_datasource.dart';
import '../../data/datasources/notification_realtime_datasource.dart';
import '../../data/repositories/notification_repository_impl.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/providers/auth_state_provider.dart';
import '../../../../core/providers/dashboard_refresh_provider.dart';
import '../../../../core/utils/app_logger.dart';

final notificationRepositoryProvider = Provider<NotificationRepository>((ref) {
  final authService = ref.watch(authServiceProvider);
  final supabase = ref.watch(supabaseClientProvider);
  return NotificationRepositoryImpl(
    NotificationRemoteDataSource(authService, supabase),
  );
});

final notificationRealtimeProvider = Provider<NotificationRealtimeSource>((
  ref,
) {
  ref.watch(authUserIdProvider);
  final source = SupabaseNotificationRealtimeSource(
    ref.watch(authServiceProvider),
    ref.watch(supabaseClientProvider),
  );
  ref.onDispose(source.dispose);
  return source;
});

final notificationControllerProvider =
    AsyncNotifierProvider<NotificationController, List<AppNotification>>(
      NotificationController.new,
    );

/// Unread badge count, derived from the loaded inbox so the shell and the
/// notifications screen can never disagree.
final unreadNotificationCountProvider = Provider<int>((ref) {
  final state = ref.watch(notificationControllerProvider);
  // Loading/error states can retain the previous account's list via AsyncValue;
  // never show its unread count for the new account.
  if (state.isLoading || state.hasError) return 0;
  final items = state.value;
  if (items == null) return 0;
  return items.where((notification) => !notification.isRead).length;
});

class NotificationController extends AsyncNotifier<List<AppNotification>> {
  int _loadSeq = 0;

  @override
  Future<List<AppNotification>> build() async {
    // Reload whenever the account changes so one user's inbox (and badge)
    // can never leak into another user's session.
    if (ref.watch(authUserIdProvider) == null) return const [];

    // Live updates: new broadcasts, reads from another device, deletions.
    // A realtime outage must not prevent the REST inbox from loading.
    try {
      await ref
          .watch(notificationRealtimeProvider)
          .watch(onChange: _refreshFromServer);
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Notification realtime setup failed',
        error: error,
        stackTrace: stackTrace,
      );
    }

    final repo = ref.watch(notificationRepositoryProvider);
    final result = await repo.loadNotifications();
    return result.fold((failure) => throw failure, (items) => items);
  }

  /// Pulls the latest inbox without flashing a loading state, so the badge and
  /// list update in place when Realtime fires. Returns false on failure so
  /// pull-to-refresh can report it without wiping the current list.
  Future<bool> _refreshFromServer() async {
    final userId = ref.read(authUserIdProvider);
    final seq = ++_loadSeq;
    final result = await ref
        .read(notificationRepositoryProvider)
        .loadNotifications();
    if (!ref.mounted ||
        ref.read(authUserIdProvider) != userId ||
        seq != _loadSeq) {
      return false;
    }
    return result.fold((_) => false, (items) {
      state = AsyncData(items);
      return true;
    });
  }

  Future<bool> markAsRead(int id) async {
    final current = state.value;
    if (current == null) return false;

    final matches = current.where((n) => n.id == id);
    if (matches.isEmpty || matches.first.isRead) return true;

    final userId = ref.read(authUserIdProvider);
    state = AsyncData(
      current.map((n) => n.id == id ? n.copyWith(isRead: true) : n).toList(),
    );

    final repo = ref.read(notificationRepositoryProvider);
    final result = await repo.markAsRead(id);
    return result.fold(
      (_) {
        if (ref.mounted && ref.read(authUserIdProvider) == userId) {
          final latest = state.value ?? current;
          state = AsyncData([
            for (final item in latest)
              item.id == id && item.isRead
                  ? item.copyWith(isRead: false)
                  : item,
          ]);
        }
        return false;
      },
      (_) {
        if (ref.mounted && ref.read(authUserIdProvider) == userId) {
          ref.read(dashboardRefreshProvider.notifier).trigger();
        }
        return true;
      },
    );
  }

  Future<bool> markAllAsRead() async {
    final current = state.value;
    if (current == null) return false;
    if (current.every((n) => n.isRead)) return true;

    final userId = ref.read(authUserIdProvider);
    final unreadIds = {
      for (final item in current)
        if (!item.isRead) item.id,
    };
    state = AsyncData(current.map((n) => n.copyWith(isRead: true)).toList());

    final repo = ref.read(notificationRepositoryProvider);
    final result = await repo.markAllAsRead();
    return result.fold(
      (_) {
        if (ref.mounted && ref.read(authUserIdProvider) == userId) {
          final latest = state.value ?? current;
          state = AsyncData([
            for (final item in latest)
              unreadIds.contains(item.id) && item.isRead
                  ? item.copyWith(isRead: false)
                  : item,
          ]);
        }
        return false;
      },
      (_) {
        if (ref.mounted && ref.read(authUserIdProvider) == userId) {
          ref.read(dashboardRefreshProvider.notifier).trigger();
        }
        return true;
      },
    );
  }

  /// Archives every read notification. Returns the number archived, or null on
  /// failure. Unread notifications are never touched.
  Future<int?> archiveReadNotifications() async {
    final current = state.value;
    if (current == null) return null;

    final readCount = current.where((n) => n.isRead).length;
    if (readCount == 0) return 0;

    final userId = ref.read(authUserIdProvider);
    final repo = ref.read(notificationRepositoryProvider);
    final result = await repo.archiveReadNotifications();
    return result.fold((_) => null, (archivedIds) {
      if (ref.mounted && ref.read(authUserIdProvider) == userId) {
        final archived = archivedIds.toSet();
        final latest = state.value ?? current;
        state = AsyncData([
          for (final item in latest)
            if (!archived.contains(item.id)) item,
        ]);
        ref.read(dashboardRefreshProvider.notifier).trigger();
      }
      return archivedIds.length;
    });
  }

  Future<bool> archiveNotification(int id) async {
    final repo = ref.read(notificationRepositoryProvider);
    final result = await repo.archiveNotification(id);
    return result.fold((_) => false, (_) => true);
  }

  /// Re-reads the inbox without flashing a loading state.
  Future<bool> refresh() => _refreshFromServer();

  /// Undoes an archive: clears `archived_at` and reloads the inbox so the
  /// message (and badge) come back. Returns false on failure.
  Future<bool> undoArchive(int id) async {
    final result = await ref
        .read(notificationRepositoryProvider)
        .restoreNotification(id);
    if (result.isLeft()) return false;
    await _refreshFromServer();
    return true;
  }

  /// Removes an already-archived notification from the local list.
  ///
  /// Kept separate from [archiveNotification] so the swipe animation can finish
  /// before the list rebuilds without the item.
  void removeArchived(int id) {
    final current = state.value;
    if (current == null) return;
    state = AsyncData(current.where((n) => n.id != id).toList());
    ref.read(dashboardRefreshProvider.notifier).trigger();
  }
}

final archivedNotificationsProvider =
    AsyncNotifierProvider<
      ArchivedNotificationsController,
      List<AppNotification>
    >(ArchivedNotificationsController.new);

class ArchivedNotificationsController
    extends AsyncNotifier<List<AppNotification>> {
  @override
  Future<List<AppNotification>> build() async {
    if (ref.watch(authUserIdProvider) == null) return const [];

    final result = await ref
        .watch(notificationRepositoryProvider)
        .loadArchivedNotifications();
    return result.fold((failure) => throw failure, (items) => items);
  }

  /// Reloads the archive without replacing loaded items on failure.
  Future<bool> refresh() async {
    final userId = ref.read(authUserIdProvider);
    final result = await ref
        .read(notificationRepositoryProvider)
        .loadArchivedNotifications();
    if (!ref.mounted || ref.read(authUserIdProvider) != userId) return false;
    return result.fold((_) => false, (items) {
      state = AsyncData(items);
      return true;
    });
  }

  /// Moves a notification back into the active inbox.
  ///
  /// Removes it from the archived list immediately, then refreshes the inbox so
  /// the restored message (and badge) appear again. Returns false on failure.
  Future<bool> restore(int id) async {
    final userId = ref.read(authUserIdProvider);
    final current = state.value;
    if (current != null) {
      state = AsyncData(current.where((n) => n.id != id).toList());
    }

    final restored = await ref
        .read(notificationControllerProvider.notifier)
        .undoArchive(id);
    if (!restored) {
      if (current != null &&
          ref.mounted &&
          ref.read(authUserIdProvider) == userId) {
        state = AsyncData(current);
      }
      return false;
    }
    return true;
  }
}
