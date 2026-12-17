import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/data/datasources/notification_realtime_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/domain/entities/app_notification.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/domain/repositories/notification_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeNotificationRepository implements NotificationRepository {
  _FakeNotificationRepository(this.items);

  List<AppNotification> items;
  bool failWrites = false;
  bool failLoads = false;
  bool failArchiveOne = false;
  bool failArchiveRead = false;
  int markAllCalls = 0;
  int loadCalls = 0;
  int archiveOneCalls = 0;
  int archiveReadCalls = 0;
  final List<int> markedIds = [];
  List<AppNotification> archivedItems = [];
  int archivedLoadCalls = 0;
  bool failRestore = false;
  int restoreCalls = 0;
  Completer<void>? loadGate;
  Completer<void>? writeGate;
  final List<Completer<void>?> loadGates = [];
  List<int>? archiveReadIds;

  @override
  Future<Result<List<AppNotification>>> loadNotifications() async {
    loadCalls++;
    final snapshot = items;
    if (loadGates.isNotEmpty) {
      final queued = loadGates.removeAt(0);
      if (queued != null) await queued.future;
    }
    final gate = loadGate;
    if (gate != null) await gate.future;
    if (failLoads) return const Left(ServerFailure('offline'));
    return Right(snapshot);
  }

  @override
  Future<Result<void>> markAsRead(int id) async {
    markedIds.add(id);
    final gate = writeGate;
    if (gate != null) await gate.future;
    if (failWrites) return const Left(ServerFailure('write failed'));
    items = items
        .map((n) => n.id == id ? _asRead(n) : n)
        .toList(growable: false);
    return const Right(null);
  }

  @override
  Future<Result<void>> markAllAsRead() async {
    markAllCalls++;
    final gate = writeGate;
    if (gate != null) await gate.future;
    if (failWrites) return const Left(ServerFailure('write failed'));
    items = items.map(_asRead).toList(growable: false);
    return const Right(null);
  }

  @override
  Future<Result<List<int>>> archiveReadNotifications() async {
    archiveReadCalls++;
    if (failArchiveRead) return const Left(ServerFailure('clear failed'));
    final ids = archiveReadIds;
    if (ids != null) return Right(ids);
    return Right(
      items.where((n) => n.isRead).map((n) => n.id).toList(growable: false),
    );
  }

  @override
  Future<Result<void>> archiveNotification(int id) async {
    archiveOneCalls++;
    if (failArchiveOne) return const Left(ServerFailure('not deleted'));
    return const Right(null);
  }

  @override
  Future<Result<List<AppNotification>>> loadArchivedNotifications() async {
    archivedLoadCalls++;
    return Right(archivedItems);
  }

  @override
  Future<Result<void>> restoreNotification(int id) async {
    restoreCalls++;
    if (failRestore) return const Left(ServerFailure('restore failed'));
    archivedItems = archivedItems.where((n) => n.id != id).toList();
    return const Right(null);
  }
}

AppNotification _asRead(AppNotification n) => AppNotification(
  id: n.id,
  title: n.title,
  body: n.body,
  type: n.type,
  isRead: true,
  createdAt: n.createdAt,
);

final _testUserProvider = NotifierProvider<_TestUserNotifier, String?>(
  _TestUserNotifier.new,
);

class _TestUserNotifier extends Notifier<String?> {
  @override
  String? build() => 'student-1';

  void setUser(String? id) => state = id;
}

class _FakeRealtimeSource implements NotificationRealtimeSource {
  void Function()? onChange;

  @override
  Future<void> watch({required void Function() onChange}) async {
    this.onChange = onChange;
  }
}

class _ThrowingRealtimeSource implements NotificationRealtimeSource {
  @override
  Future<void> watch({required void Function() onChange}) async {
    throw Exception('realtime down');
  }
}

List<AppNotification> _seed() => [
  AppNotification(
    id: 1,
    title: 'Briefing',
    isRead: false,
    createdAt: DateTime(2026, 10, 27),
  ),
  AppNotification(
    id: 2,
    title: 'Deadline',
    isRead: false,
    createdAt: DateTime(2026, 10, 26),
  ),
  AppNotification(
    id: 3,
    title: 'Old news',
    isRead: true,
    createdAt: DateTime(2026, 10, 20),
  ),
];

void main() {
  late _FakeNotificationRepository repo;
  late _FakeRealtimeSource realtime;
  late ProviderContainer container;

  Future<void> setUpContainer() async {
    container = ProviderContainer(
      overrides: [
        authUserIdProvider.overrideWithValue('student-1'),
        notificationRepositoryProvider.overrideWithValue(repo),
        notificationRealtimeProvider.overrideWithValue(realtime),
      ],
    );
    addTearDown(container.dispose);
    await container.read(notificationControllerProvider.future);
  }

  setUp(() {
    repo = _FakeNotificationRepository(_seed());
    realtime = _FakeRealtimeSource();
  });

  group('unread count', () {
    test('counts only unread notifications', () async {
      await setUpContainer();

      expect(container.read(unreadNotificationCountProvider), 2);
    });

    test('drops to zero when every notification is read', () async {
      await setUpContainer();
      repo.items = repo.items.map(_asRead).toList();
      container.invalidate(notificationControllerProvider);

      await container.read(notificationControllerProvider.future);

      expect(container.read(unreadNotificationCountProvider), 0);
    });

    test(
      'reports zero while the new account loads or after its load fails',
      () async {
        final scoped = ProviderContainer(
          retry: (retryCount, error) => null,
          overrides: [
            authUserIdProvider.overrideWith(
              (ref) => ref.watch(_testUserProvider),
            ),
            notificationRepositoryProvider.overrideWithValue(repo),
            notificationRealtimeProvider.overrideWithValue(realtime),
          ],
        );
        addTearDown(scoped.dispose);
        scoped.listen(notificationControllerProvider, (_, _) {});
        await scoped.read(notificationControllerProvider.future);
        expect(scoped.read(unreadNotificationCountProvider), 2);

        final gate = Completer<void>();
        repo.loadGate = gate;
        repo.failLoads = true;
        scoped.read(_testUserProvider.notifier).setUser('student-2');
        await scoped.pump();
        expect(scoped.read(unreadNotificationCountProvider), 0);

        gate.complete();
        await scoped.pump();
        await scoped.pump();
        expect(scoped.read(unreadNotificationCountProvider), 0);
      },
    );
  });

  group('markAsRead', () {
    test('marks only the tapped notification as read', () async {
      await setUpContainer();

      final marked = await container
          .read(notificationControllerProvider.notifier)
          .markAsRead(1);

      expect(marked, isTrue);
      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.firstWhere((n) => n.id == 1).isRead, isTrue);
      expect(items.firstWhere((n) => n.id == 2).isRead, isFalse);
      expect(container.read(unreadNotificationCountProvider), 1);
    });

    test('does not write again for an already-read notification', () async {
      await setUpContainer();

      final marked = await container
          .read(notificationControllerProvider.notifier)
          .markAsRead(3);

      expect(marked, isTrue);
      expect(repo.markedIds, isEmpty);
    });

    test('rolls back the optimistic update when the write fails', () async {
      await setUpContainer();
      repo.failWrites = true;

      final marked = await container
          .read(notificationControllerProvider.notifier)
          .markAsRead(1);

      expect(marked, isFalse);
      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.firstWhere((n) => n.id == 1).isRead, isFalse);
      expect(container.read(unreadNotificationCountProvider), 2);
    });

    test(
      'rollback keeps notifications that arrived during the write',
      () async {
        await setUpContainer();
        final gate = Completer<void>();
        repo.writeGate = gate;
        repo.failWrites = true;
        final pending = container
            .read(notificationControllerProvider.notifier)
            .markAsRead(1);

        repo.items = [
          AppNotification(
            id: 99,
            title: 'Arrived during write',
            isRead: false,
            createdAt: DateTime(2026, 10, 27),
          ),
          ...repo.items,
        ];
        realtime.onChange!();
        await container.pump();
        await container.pump();
        expect(
          container
              .read(notificationControllerProvider)
              .requireValue
              .any((n) => n.id == 99),
          isTrue,
        );

        gate.complete();
        await pending;
        await container.pump();

        final items = container
            .read(notificationControllerProvider)
            .requireValue;
        expect(items.any((n) => n.id == 99), isTrue);
        expect(items.firstWhere((n) => n.id == 1).isRead, isFalse);
      },
    );

    test(
      'does not restore the previous account list after an account switch',
      () async {
        final scoped = ProviderContainer(
          overrides: [
            authUserIdProvider.overrideWith(
              (ref) => ref.watch(_testUserProvider),
            ),
            notificationRepositoryProvider.overrideWithValue(repo),
            notificationRealtimeProvider.overrideWithValue(realtime),
          ],
        );
        addTearDown(scoped.dispose);
        scoped.listen(notificationControllerProvider, (_, _) {});
        await scoped.read(notificationControllerProvider.future);

        final gate = Completer<void>();
        repo.writeGate = gate;
        repo.failWrites = true;
        final pending = scoped
            .read(notificationControllerProvider.notifier)
            .markAsRead(1);
        repo.writeGate = null;
        repo.items = [
          AppNotification(
            id: 20,
            title: 'Account B update',
            isRead: false,
            createdAt: DateTime(2026, 10, 27),
          ),
        ];
        scoped.read(_testUserProvider.notifier).setUser('student-2');
        await scoped.read(notificationControllerProvider.future);

        gate.complete();
        await pending;
        await scoped.pump();

        final items = scoped.read(notificationControllerProvider).requireValue;
        expect(items.single.title, 'Account B update');
      },
    );
  });

  group('markAllAsRead', () {
    test('marks every notification as read', () async {
      await setUpContainer();

      final marked = await container
          .read(notificationControllerProvider.notifier)
          .markAllAsRead();

      expect(marked, isTrue);
      expect(repo.markAllCalls, 1);
      expect(container.read(unreadNotificationCountProvider), 0);
    });

    test('rolls back when the write fails', () async {
      await setUpContainer();
      repo.failWrites = true;

      final marked = await container
          .read(notificationControllerProvider.notifier)
          .markAllAsRead();

      expect(marked, isFalse);
      expect(container.read(unreadNotificationCountProvider), 2);
    });

    test(
      'rollback keeps notifications that arrived during the write',
      () async {
        await setUpContainer();
        final gate = Completer<void>();
        repo.writeGate = gate;
        repo.failWrites = true;
        final pending = container
            .read(notificationControllerProvider.notifier)
            .markAllAsRead();

        repo.items = [
          AppNotification(
            id: 99,
            title: 'Arrived during write',
            isRead: false,
            createdAt: DateTime(2026, 10, 27),
          ),
          ...repo.items,
        ];
        realtime.onChange!();
        await container.pump();
        await container.pump();

        gate.complete();
        await pending;
        await container.pump();

        final items = container
            .read(notificationControllerProvider)
            .requireValue;
        expect(items.any((n) => n.id == 99), isTrue);
        expect(items.firstWhere((n) => n.id == 1).isRead, isFalse);
      },
    );
  });

  group('refresh', () {
    test('reports failure and keeps the loaded list', () async {
      await setUpContainer();
      repo.failLoads = true;

      final refreshed = await container
          .read(notificationControllerProvider.notifier)
          .refresh();

      expect(refreshed, isFalse);
      expect(container.read(notificationControllerProvider).hasError, isFalse);
      expect(
        container.read(notificationControllerProvider).requireValue,
        hasLength(3),
      );
    });

    test('ignores an older refresh that finishes after a newer one', () async {
      await setUpContainer();
      final older = Completer<void>();
      final newer = Completer<void>();
      repo.loadGates.addAll([older, newer]);
      final first = container
          .read(notificationControllerProvider.notifier)
          .refresh();
      repo.items = [
        AppNotification(
          id: 20,
          title: 'Newer inbox',
          isRead: false,
          createdAt: DateTime(2026, 10, 28),
        ),
      ];
      final second = container
          .read(notificationControllerProvider.notifier)
          .refresh();

      newer.complete();
      await second;
      older.complete();
      await first;
      await container.pump();

      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.single.title, 'Newer inbox');
    });

    test(
      'does not overwrite the new account inbox with a late refresh',
      () async {
        final scoped = ProviderContainer(
          overrides: [
            authUserIdProvider.overrideWith(
              (ref) => ref.watch(_testUserProvider),
            ),
            notificationRepositoryProvider.overrideWithValue(repo),
            notificationRealtimeProvider.overrideWithValue(realtime),
          ],
        );
        addTearDown(scoped.dispose);
        scoped.listen(notificationControllerProvider, (_, _) {});
        await scoped.read(notificationControllerProvider.future);

        final gate = Completer<void>();
        repo.loadGate = gate;
        final pending = scoped
            .read(notificationControllerProvider.notifier)
            .refresh();
        repo.loadGate = null;
        repo.items = [
          AppNotification(
            id: 20,
            title: 'Account B inbox',
            isRead: false,
            createdAt: DateTime(2026, 10, 27),
          ),
        ];
        scoped.read(_testUserProvider.notifier).setUser('student-2');
        await scoped.read(notificationControllerProvider.future);
        expect(
          scoped.read(notificationControllerProvider).requireValue.single.title,
          'Account B inbox',
        );

        gate.complete();
        await pending;
        await scoped.pump();

        expect(
          scoped.read(notificationControllerProvider).requireValue.single.title,
          'Account B inbox',
        );
      },
    );
  });

  group('realtime', () {
    test('loads the inbox even when realtime setup fails', () async {
      final scoped = ProviderContainer(
        retry: (retryCount, error) => null,
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          notificationRepositoryProvider.overrideWithValue(repo),
          notificationRealtimeProvider.overrideWithValue(
            _ThrowingRealtimeSource(),
          ),
        ],
      );
      addTearDown(scoped.dispose);

      final items = await scoped.read(notificationControllerProvider.future);

      expect(items, hasLength(3));
      expect(scoped.read(notificationControllerProvider).hasError, isFalse);
    });

    test('refreshes the inbox when a database change arrives', () async {
      await setUpContainer();
      expect(repo.loadCalls, 1);

      repo.items = [
        AppNotification(
          id: 99,
          title: 'Just arrived',
          isRead: false,
          createdAt: DateTime(2026, 10, 27),
        ),
        ...repo.items,
      ];
      realtime.onChange!();
      await container.pump();

      expect(repo.loadCalls, 2);
      expect(container.read(unreadNotificationCountProvider), 3);
    });
  });

  group('archiveNotification', () {
    test(
      'reports success and leaves removal to the dismiss animation',
      () async {
        await setUpContainer();

        final deleted = await container
            .read(notificationControllerProvider.notifier)
            .archiveNotification(1);

        expect(deleted, isTrue);
        expect(repo.archiveOneCalls, 1);
        expect(
          container
              .read(notificationControllerProvider)
              .requireValue
              .any((n) => n.id == 1),
          isTrue,
        );
      },
    );

    test('removeArchived drops the item locally', () async {
      await setUpContainer();

      container.read(notificationControllerProvider.notifier).removeArchived(1);

      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.any((n) => n.id == 1), isFalse);
      expect(container.read(unreadNotificationCountProvider), 1);
    });

    test('reports failure and keeps the item', () async {
      await setUpContainer();
      repo.failArchiveOne = true;

      final deleted = await container
          .read(notificationControllerProvider.notifier)
          .archiveNotification(1);

      expect(deleted, isFalse);
      expect(container.read(notificationControllerProvider).hasError, isFalse);
      expect(
        container
            .read(notificationControllerProvider)
            .requireValue
            .any((n) => n.id == 1),
        isTrue,
      );
    });
  });

  group('archiveReadNotifications', () {
    test('removes read items and keeps unread ones', () async {
      await setUpContainer();

      final cleared = await container
          .read(notificationControllerProvider.notifier)
          .archiveReadNotifications();

      expect(cleared, 1);
      expect(repo.archiveReadCalls, 1);

      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.any((n) => n.id == 3), isFalse);
      expect(items.where((n) => !n.isRead).length, 2);
    });

    test(
      'returns 0 without calling the repository when nothing is read',
      () async {
        await setUpContainer();
        repo.items = repo.items.map((n) => n.copyWith(isRead: false)).toList();
        container.invalidate(notificationControllerProvider);
        await container.read(notificationControllerProvider.future);

        final cleared = await container
            .read(notificationControllerProvider.notifier)
            .archiveReadNotifications();

        expect(cleared, 0);
        expect(repo.archiveReadCalls, 0);
      },
    );

    test('returns null and keeps the list when the write fails', () async {
      await setUpContainer();
      repo.failArchiveRead = true;

      final cleared = await container
          .read(notificationControllerProvider.notifier)
          .archiveReadNotifications();

      expect(cleared, isNull);
      expect(container.read(notificationControllerProvider).hasError, isFalse);
      expect(
        container.read(notificationControllerProvider).requireValue.length,
        3,
      );
    });

    test('removes only the notifications archived by the server', () async {
      await setUpContainer();
      await container
          .read(notificationControllerProvider.notifier)
          .markAsRead(2);
      repo.archiveReadIds = [3];
      repo.items = repo.items.map(_asRead).toList();

      final cleared = await container
          .read(notificationControllerProvider.notifier)
          .archiveReadNotifications();

      expect(cleared, 1);
      final items = container.read(notificationControllerProvider).requireValue;
      expect(items.any((n) => n.id == 3), isFalse);
      expect(items.any((n) => n.id == 1), isTrue);
      expect(items.any((n) => n.id == 2), isTrue);
    });
  });

  group('session changes', () {
    test('reloads the inbox when the auth state changes', () async {
      final authEvents = StreamController<AuthState>.broadcast();
      addTearDown(authEvents.close);

      final container = ProviderContainer(
        overrides: [
          authUserIdProvider.overrideWith((ref) {
            final auth = ref.watch(authStateProvider);
            return auth.hasValue ? 'student-2' : 'student-1';
          }),
          notificationRepositoryProvider.overrideWithValue(repo),
          notificationRealtimeProvider.overrideWithValue(realtime),
          authStateProvider.overrideWith((ref) => authEvents.stream),
        ],
      );
      addTearDown(container.dispose);
      container.listen(
        notificationControllerProvider,
        (_, _) {},
        fireImmediately: true,
      );

      await container.read(notificationControllerProvider.future);
      expect(repo.loadCalls, 1);

      authEvents.add(const AuthState(AuthChangeEvent.signedOut, null));
      await Future<void>.delayed(Duration.zero);
      await container.pump();
      await container.read(notificationControllerProvider.future);

      expect(repo.loadCalls, 2);
    });
  });
  group('archived notifications', () {
    test('loads archived items separately from the inbox', () async {
      await setUpContainer();
      repo.archivedItems = [_seed().first];

      final items = await container.read(archivedNotificationsProvider.future);

      expect(items.single.id, 1);
    });

    test('restore removes the item and refreshes the inbox', () async {
      await setUpContainer();
      repo.archivedItems = [_seed().first];
      await container.read(archivedNotificationsProvider.future);

      final ok = await container
          .read(archivedNotificationsProvider.notifier)
          .restore(1);

      expect(ok, isTrue);
      expect(container.read(archivedNotificationsProvider).value, isEmpty);
      expect(repo.restoreCalls, 1);
      expect(repo.loadCalls, greaterThan(1));
    });

    test('reloads when the archive is opened again', () async {
      await setUpContainer();
      await container.read(archivedNotificationsProvider.future);
      expect(repo.archivedLoadCalls, 1);

      container.invalidate(archivedNotificationsProvider);
      await container.read(archivedNotificationsProvider.future);

      expect(repo.archivedLoadCalls, 2);
    });

    test('a failed restore keeps the archived item', () async {
      await setUpContainer();
      repo.archivedItems = [_seed().first];
      repo.failRestore = true;
      await container.read(archivedNotificationsProvider.future);

      final ok = await container
          .read(archivedNotificationsProvider.notifier)
          .restore(1);

      expect(ok, isFalse);
      expect(container.read(archivedNotificationsProvider).value?.single.id, 1);
    });

    test('undoArchive refreshes the inbox', () async {
      await setUpContainer();
      await container.read(notificationControllerProvider.future);
      final loadsBefore = repo.loadCalls;

      final ok = await container
          .read(notificationControllerProvider.notifier)
          .undoArchive(1);

      expect(ok, isTrue);
      expect(repo.restoreCalls, 1);
      expect(repo.loadCalls, greaterThan(loadsBefore));
    });

    test('undoArchive reports a failed restore', () async {
      await setUpContainer();
      await container.read(notificationControllerProvider.future);
      repo.failRestore = true;

      final ok = await container
          .read(notificationControllerProvider.notifier)
          .undoArchive(1);

      expect(ok, isFalse);
    });
  });
}
