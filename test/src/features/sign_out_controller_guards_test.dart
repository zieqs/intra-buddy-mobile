import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/repositories/chat_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/providers/chat_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/domain/repositories/checklist_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/checklist/presentation/providers/checklist_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/jobs/domain/repositories/job_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/jobs/presentation/providers/job_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/domain/repositories/logbook_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/logbook/presentation/providers/logbook_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/domain/repositories/document_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/my_documents/presentation/providers/document_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/domain/repositories/notification_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/notifications/presentation/providers/notification_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/domain/repositories/profile_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/profile/presentation/providers/profile_controller.dart';
import 'package:mocktail/mocktail.dart';

class _MockChecklistRepository extends Mock implements ChecklistRepository {}

class _MockJobRepository extends Mock implements JobRepository {}

class _MockLogbookRepository extends Mock implements LogbookRepository {}

class _MockDocumentRepository extends Mock implements DocumentRepository {}

class _MockNotificationRepository extends Mock
    implements NotificationRepository {}

class _MockProfileRepository extends Mock implements ProfileRepository {}

class _MockChatRepository extends Mock implements ChatRepository {}

void main() {
  test('user-scoped controllers return empty state when signed out', () async {
    final checklist = _MockChecklistRepository();
    final jobs = _MockJobRepository();
    final logbook = _MockLogbookRepository();
    final documents = _MockDocumentRepository();
    final notifications = _MockNotificationRepository();
    final profile = _MockProfileRepository();
    final chat = _MockChatRepository();

    final container = ProviderContainer(
      overrides: [
        authUserIdProvider.overrideWithValue(null),
        checklistRepositoryProvider.overrideWithValue(checklist),
        jobRepositoryProvider.overrideWithValue(jobs),
        logbookRepositoryProvider.overrideWithValue(logbook),
        documentRepositoryProvider.overrideWithValue(documents),
        notificationRepositoryProvider.overrideWithValue(notifications),
        profileRepositoryProvider.overrideWithValue(profile),
        chatRepositoryProvider.overrideWithValue(chat),
      ],
    );
    addTearDown(container.dispose);

    expect(await container.read(checklistControllerProvider.future), isEmpty);
    expect(await container.read(jobControllerProvider.future), isEmpty);
    expect(await container.read(logbookControllerProvider.future), isEmpty);
    expect(await container.read(documentControllerProvider.future), isEmpty);
    expect(
      await container.read(notificationControllerProvider.future),
      isEmpty,
    );
    expect(await container.read(archivedNotificationsProvider.future), isEmpty);
    expect(await container.read(sessionsProvider.future), isEmpty);
    expect(await container.read(messagesProvider('session-1').future), isEmpty);
    final loadedProfile = await container.read(
      profileControllerProvider.future,
    );
    expect(loadedProfile.id, isEmpty);

    verifyNever(() => checklist.loadChecklist());
    verifyNever(() => jobs.loadApplications());
    verifyNever(() => logbook.loadWeeks());
    verifyNever(() => documents.loadDocuments());
    verifyNever(() => notifications.loadNotifications());
    verifyNever(() => notifications.loadArchivedNotifications());
    verifyNever(() => chat.loadSessions());
    verifyNever(() => chat.loadMessages(any()));
    verifyNever(() => profile.loadProfile());
  });
}
