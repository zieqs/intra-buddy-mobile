import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/domain/entities/user.dart';
import 'package:intra_buddy_mobile_v2/src/features/auth/presentation/providers/auth_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/domain/entities/checklist_item.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/domain/repositories/checklist_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/presentation/providers/checklist_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/domain/build_journey.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/celebration_feedback.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/celebration_providers.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/providers/journey_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/journey/presentation/screens/home_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';

class _FakeAuthController extends AuthController {
  @override
  Future<User?> build() async => const User(
    id: 'student-1',
    email: 'aisyah@s.unikl.edu.my',
    fullName: 'Aisyah',
  );
}

class _FailingChecklistRepository implements ChecklistRepository {
  @override
  Future<Result<List<ChecklistItem>>> loadChecklist() async =>
      const Right<Failure, List<ChecklistItem>>([
        ChecklistItem(
          id: 1,
          checklistItemId: 1,
          title: 'Attend INTRA briefing',
          isCompleted: false,
          isRequired: true,
          phase: 'before',
          displayOrder: 0,
        ),
      ]);

  @override
  Future<Result<ChecklistItem>> toggleItem(
    int checklistId,
    bool completed,
  ) async => const Left(ServerFailure('offline'));
}

void main() {
  testWidgets('shows an error and does not celebrate when a milestone fails', (
    tester,
  ) async {
    final journey = buildJourney(
      checklist: const [
        ChecklistItem(
          id: 1,
          checklistItemId: 1,
          title: 'Attend INTRA briefing',
          isCompleted: false,
          isRequired: true,
          phase: 'before',
          displayOrder: 0,
        ),
      ],
      weeks: const [],
      semesterStart: DateTime(2026, 9, 18),
      semesterEnd: DateTime(2027, 1, 31),
      semesterName: 'INTRA Session 1',
      now: DateTime(2026, 10, 31),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          checklistRepositoryProvider.overrideWithValue(
            _FailingChecklistRepository(),
          ),
          journeyProvider.overrideWith((ref) async => journey),
          unreadNotificationCountProvider.overrideWithValue(0),
          celebrationFeedbackProvider.overrideWithValue(
            CelebrationFeedback(playSound: () async {}),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mark done').first);
    await tester.pumpAndSettle();
    expect(find.text('MILESTONE'), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Mark done'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Couldn't update. Try again."), findsOneWidget);
    expect(find.text('Milestone done!'), findsNothing);
  });
}
