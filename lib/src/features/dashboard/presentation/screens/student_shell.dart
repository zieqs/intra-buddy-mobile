import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:intra_buddy_mobile_v2/src/app/navigation_keys.dart';
import 'package:intra_buddy_mobile_v2/src/app/notification_navigation.dart';
import 'package:intra_buddy_mobile_v2/src/app/startup_intent.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_colors.dart';
import 'package:intra_buddy_mobile_v2/src/app/ui/buddy_dock.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/tab_index_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';

class StudentShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const StudentShell({super.key, required this.navigationShell});

  @override
  ConsumerState<StudentShell> createState() => _StudentShellState();
}

class _StudentShellState extends ConsumerState<StudentShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!StartupIntent.openLogbook || !mounted) return;
      StartupIntent.openLogbook = false;
      openLogbookFromNotification(appRootNavigatorKey);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationControllerProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    final currentBranch = navigationShell.currentIndex;
    final userId = ref.watch(authUserIdProvider);
    final tabNotifier = ref.read(currentTabIndexProvider.notifier);
    if (tabNotifier.currentValue != currentBranch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        tabNotifier.setIndex(currentBranch);
      });
    }

    return Scaffold(
      backgroundColor: context.page,
      // A fresh account must never inherit the previous account's local screen
      // state (journey cache, scroll position, form fields).
      body: KeyedSubtree(
        key: ValueKey('shell-$userId'),
        child: navigationShell,
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: BuddyDock(
          currentIndex: currentBranch,
          onSelected: (index) => navigationShell.goBranch(index),
        ),
      ),
    );
  }
}
