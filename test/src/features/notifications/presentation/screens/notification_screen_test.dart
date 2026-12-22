import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/network/supabase_client_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/data/datasources/notification_realtime_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/domain/entities/app_notification.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/domain/repositories/notification_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/screens/notification_screen.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _MockSupabaseClient extends Mock implements SupabaseClient {}

class _FakeRealtimeSource implements NotificationRealtimeSource {
  @override
  Future<void> watch({required void Function() onChange}) async {}
}

class _FakeNotificationRepository implements NotificationRepository {
  _FakeNotificationRepository(this.items);

  List<AppNotification> items;
  final List<AppNotification> archivedItems = [];
  int restoreCalls = 0;
  int markReadCalls = 0;
  int markAllCalls = 0;
  bool failRestore = false;
  bool failMarkRead = false;
  bool failMarkAll = false;

  @override
  Future<Result<List<AppNotification>>> loadNotifications() async =>
      Right(List.of(items));

  @override
  Future<Result<List<AppNotification>>> loadArchivedNotifications() async =>
      Right(List.of(archivedItems));

  @override
  Future<Result<void>> markAsRead(int id) async {
    markReadCalls++;
    if (failMarkRead) return const Left(ServerFailure('offline'));
    return const Right(null);
  }

  @override
  Future<Result<void>> markAllAsRead() async {
    markAllCalls++;
    if (failMarkAll) return const Left(ServerFailure('offline'));
    return const Right(null);
  }

  @override
  Future<Result<List<int>>> archiveReadNotifications() async =>
      const Right(<int>[]);

  @override
  Future<Result<void>> archiveNotification(int id) async {
    final matches = items.where((n) => n.id == id).toList();
    items = items.where((n) => n.id != id).toList();
    archivedItems.addAll(matches);
    return const Right(null);
  }

  @override
  Future<Result<void>> restoreNotification(int id) async {
    restoreCalls++;
    if (failRestore) return const Left(ServerFailure('restore failed'));
    final matches = archivedItems.where((n) => n.id == id).toList();
    archivedItems.removeWhere((n) => n.id == id);
    items = [...items, ...matches];
    return const Right(null);
  }
}

AppNotification _notification(int id, String title, {bool isRead = true}) =>
    AppNotification(
      id: id,
      title: title,
      body: '$title body',
      isRead: isRead,
      createdAt: DateTime.now(),
    );

void main() {
  late _FakeNotificationRepository repo;

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool isRead = true,
    List<AppNotification>? items,
  }) async {
    repo = _FakeNotificationRepository(
      items ?? [_notification(1, 'Briefing', isRead: isRead)],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          notificationRepositoryProvider.overrideWithValue(repo),
          notificationRealtimeProvider.overrideWithValue(_FakeRealtimeSource()),
          supabaseClientProvider.overrideWithValue(_MockSupabaseClient()),
        ],
        child: const MaterialApp(home: NotificationScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('labels an unread notification', (tester) async {
    await pumpScreen(tester, isRead: false);

    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('groups by the local calendar day', (tester) async {
    final now = DateTime.now();
    final localEarlyToday = DateTime(now.year, now.month, now.day, 0, 30);
    await pumpScreen(
      tester,
      items: [
        AppNotification(
          id: 1,
          title: 'Early morning update',
          body: 'body',
          isRead: true,
          createdAt: localEarlyToday.toUtc(),
        ),
      ],
    );

    expect(find.text('Today'), findsOneWidget);
  });

  testWidgets('does not label a read notification', (tester) async {
    await pumpScreen(tester);

    expect(find.text('New'), findsNothing);
  });

  testWidgets('reports a failed mark-all-read and rolls back the label', (
    tester,
  ) async {
    await pumpScreen(tester, isRead: false);
    repo.failMarkAll = true;

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();

    expect(repo.markAllCalls, 1);
    expect(
      find.text("Couldn't mark notifications as read. Try again."),
      findsOneWidget,
    );
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('reports a failed mark-read and keeps the unread label', (
    tester,
  ) async {
    await pumpScreen(tester, isRead: false);
    repo.failMarkRead = true;

    await tester.tap(find.text('Briefing'));
    await tester.pumpAndSettle();

    expect(repo.markReadCalls, 1);
    expect(
      find.text("Couldn't mark the notification as read. Try again."),
      findsOneWidget,
    );
    expect(find.text('New'), findsOneWidget);
  });

  testWidgets('archives from the options menu with Undo', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Notification options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();

    expect(find.text('Briefing'), findsNothing);
    expect(find.text('Notification archived'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('swiping a notification shows an Undo snackbar', (tester) async {
    await pumpScreen(tester);

    await tester.drag(find.text('Briefing'), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(find.text('Notification archived'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(find.text('Briefing'), findsNothing);
  });

  testWidgets('Undo replaces a message that is still on screen', (
    tester,
  ) async {
    await pumpScreen(tester);

    ScaffoldMessenger.of(
      tester.element(find.byType(NotificationScreen)),
    ).showSnackBar(
      const SnackBar(content: Text('Archived 3 read notifications.')),
    );
    await tester.pump();

    await tester.drag(find.text('Briefing'), const Offset(-600, 0));
    await tester.pumpAndSettle();

    expect(find.text('Archived 3 read notifications.'), findsNothing);
    expect(find.text('Notification archived'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('Undo restores the notification to the inbox', (tester) async {
    await pumpScreen(tester);

    await tester.drag(find.text('Briefing'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(repo.restoreCalls, 1);
    expect(repo.archivedItems, isEmpty);
    expect(find.text('Briefing'), findsOneWidget);
  });

  testWidgets('a failed Undo reports the failure and keeps it archived', (
    tester,
  ) async {
    await pumpScreen(tester);
    repo.failRestore = true;

    await tester.drag(find.text('Briefing'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(repo.restoreCalls, 1);
    expect(repo.archivedItems, hasLength(1));
    expect(find.text('Briefing'), findsNothing);
    expect(
      find.text("Couldn't restore the notification. Please try again."),
      findsOneWidget,
    );
  });
}
