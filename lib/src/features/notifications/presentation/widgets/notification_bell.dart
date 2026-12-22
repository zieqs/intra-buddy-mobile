import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/notification_controller.dart';

/// Bell icon with an unread badge.
///
/// Watches the notifications inbox, so the badge stays in sync with any
/// read/delete action taken elsewhere in the app. App-resume refresh is owned
/// once by [StudentShell] rather than by each mounted bell.
class NotificationBell extends ConsumerWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationCountProvider);

    return IconButton(
      tooltip: unread > 0 ? 'Notifications — $unread unread' : 'Notifications',
      onPressed: () => context.push('/notifications'),
      icon: Badge.count(
        count: unread,
        maxCount: 99,
        isLabelVisible: unread > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}
