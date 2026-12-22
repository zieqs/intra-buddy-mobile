import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/ui/empty_state.dart';
import '../../domain/entities/app_notification.dart';
import '../notification_time.dart';
import '../providers/notification_controller.dart';

/// Read-only archive of notifications the student dismissed from the inbox.
///
/// Archived rows are retained for INTRA records; this screen makes them
/// reachable again and lets the student restore one to the inbox.
class ArchivedNotificationsScreen extends ConsumerWidget {
  const ArchivedNotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(archivedNotificationsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Archived')),
      body: RefreshIndicator(
        onRefresh: () => _refresh(context, ref),
        child: state.when(
          loading: () =>
              _scrollableFill(const Center(child: CircularProgressIndicator())),
          error: (error, _) => _scrollableFill(
            EmptyState(
              headline: "Couldn't load archived notifications.",
              body: 'Check your connection and try again.',
              actionLabel: 'Try again',
              onAction: () => ref.invalidate(archivedNotificationsProvider),
            ),
          ),
          data: (items) {
            if (items.isEmpty) {
              return _scrollableFill(
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.archive_outlined,
                        size: 64,
                        color: context.muted,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No archived notifications',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Notifications you archive stay here for reference. '
                        'Restore one to see it in your inbox again.',
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: context.muted),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, index) =>
                  _ArchivedCard(notification: items[index]),
            );
          },
        ),
      ),
    );
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final refreshed = await ref
        .read(archivedNotificationsProvider.notifier)
        .refresh();
    if (!refreshed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            "Couldn't refresh archived notifications. Check your connection.",
          ),
        ),
      );
    }
  }

  Widget _scrollableFill(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }
}

class _ArchivedCard extends ConsumerWidget {
  const _ArchivedCard({required this.notification});

  final AppNotification notification;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (notification.title != null)
                    Text(
                      notification.title!,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  if (notification.body != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      notification.body!,
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: context.muted),
                    ),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    timeAgo(notification.createdAt),
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: context.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => _restore(context, ref),
              child: const Text('Restore'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final restored = await ref
        .read(archivedNotificationsProvider.notifier)
        .restore(notification.id);
    if (!context.mounted) return;

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          restored
              ? 'Notification restored to your inbox.'
              : "Couldn't restore the notification. Please try again.",
        ),
      ),
    );
  }
}
