import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/tokens.dart';
import '../../../../app/ui/ui.dart';
import '../../../../core/providers/auth_state_provider.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../checklist/presentation/providers/checklist_controller.dart';
import '../../../notifications/presentation/providers/notification_controller.dart';
import '../../../notifications/presentation/widgets/notification_bell.dart';
import '../../domain/journey.dart';
import '../celebration_controller.dart';
import '../celebration_providers.dart';
import '../celebration_sound_settings.dart';
import '../providers/journey_provider.dart';
import '../widgets/home_view.dart';
import '../widgets/milestone_sheet.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  Journey? _lastJourney;
  String? _journeyUserId;

  @override
  Widget build(BuildContext context) {
    final journeyAsync = ref.watch(journeyProvider);
    final userId = ref.watch(authUserIdProvider);
    final auth = ref.watch(authControllerProvider);
    final userName = auth.value?.fullName ?? 'Student';

    // Never show the previous account's journey while the new one loads.
    if (userId != _journeyUserId) {
      _journeyUserId = userId;
      _lastJourney = null;
    }
    // Riverpod keeps the previous value in AsyncLoading/AsyncError. Never
    // adopt that retained value, or a failed load for a new account would
    // display the previous account's journey.
    if (!journeyAsync.isLoading && !journeyAsync.hasError) {
      _lastJourney = journeyAsync.value ?? _lastJourney;
    }
    final journey = _lastJourney;

    final topBar = BuddyTopBar(
      brand: 'Journey',
      streak: journey?.streak ?? 0,
      userName: userName,
      bell: const NotificationBell(),
      onProfile: () => context.push('/profile'),
      onStreakTap: () => context.go('/logbook'),
    );

    if (journey == null) {
      if (journeyAsync.hasError) {
        return BuddyScaffold(
          topBar: topBar,
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                headline: "Couldn't load your journey.",
                body: 'Check your connection and try again.',
                actionLabel: 'Try again',
                onAction: () => ref.invalidate(journeyProvider),
              ),
            ),
          ],
        );
      }

      return BuddyScaffold(
        topBar: topBar,
        slivers: const [
          SliverPadding(
            padding: EdgeInsets.all(AppSpacing.xl),
            sliver: SliverToBoxAdapter(child: _Skeleton()),
          ),
        ],
      );
    }

    return HomeView(
      journey: journey,
      userName: userName,
      bell: const NotificationBell(),
      onProfile: () => context.push('/profile'),
      onLogbook: () => context.go('/logbook'),
      onAction: _handleNode,
      onRefresh: () async {
        ref.invalidate(journeyProvider);
        ref.invalidate(notificationControllerProvider);
        try {
          await ref.read(journeyProvider.future);
        } catch (error, stackTrace) {
          AppLogger.warning(
            'Journey refresh failed',
            error: error,
            stackTrace: stackTrace,
          );
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text("Couldn't refresh. Check your connection."),
            ),
          );
        }
      },
    );
  }

  Future<void> _handleNode(JourneyNode node) async {
    if (node.isWeek) {
      context.go('/logbook');
      return;
    }

    final action = await showMilestoneSheet(context, node: node);
    if (action == null || !mounted) return;

    final sourceId = node.sourceId;
    if (sourceId == null) return;

    final saving = showSavingOverlay(
      context,
      label: action == MilestoneAction.complete ? 'Saving…' : 'Updating…',
    );

    var failed = false;
    var refreshFailed = false;
    Journey? updated;
    try {
      await ref.read(checklistControllerProvider.future);
      final ok = await ref
          .read(checklistControllerProvider.notifier)
          .toggleItem(sourceId, action == MilestoneAction.complete);

      if (!ok) {
        failed = true;
      } else {
        ref.invalidate(journeyProvider);
        try {
          final reloaded = await ref.read(journeyProvider.future);
          updated = reloaded;
          final expected = action == MilestoneAction.complete;
          final updatedNode = _findNode(reloaded, node.id);
          if (updatedNode == null || updatedNode.isCompleted != expected) {
            failed = true;
            updated = null;
          }
        } catch (error, stackTrace) {
          refreshFailed = true;
          updated = null;
          AppLogger.warning(
            'Journey refresh after milestone failed',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }
    } catch (error, stackTrace) {
      failed = true;
      updated = null;
      AppLogger.warning(
        'Milestone update failed',
        error: error,
        stackTrace: stackTrace,
      );
    } finally {
      saving.remove();
    }

    if (!mounted) return;

    if (failed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't update. Try again.")),
      );
      return;
    }

    if (refreshFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Milestone updated, but the journey couldn't refresh."),
        ),
      );
      return;
    }

    if (updated == null) return;
    if (action == MilestoneAction.complete) {
      await celebrate(
        context: context,
        node: node,
        journey: updated,
        feedback: ref.read(celebrationFeedbackProvider),
        soundEnabled: ref.read(celebrationSoundEnabledProvider).value ?? true,
      );
    }
  }

  JourneyNode? _findNode(Journey journey, String id) {
    for (final chapter in journey.chapters) {
      for (final candidate in chapter.nodes) {
        if (candidate.id == id) return candidate;
      }
    }
    return null;
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget block() => Container(
      height: 56,
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      decoration: BoxDecoration(
        color: context.card,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: context.line, width: 1.5),
      ),
    );

    return Column(children: [block(), block(), block()]);
  }
}
