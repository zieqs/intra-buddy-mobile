import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/app/theme/app_theme.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/entities/chat_message.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/entities/chat_session.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/repositories/chat_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/providers/chat_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/widgets/chat_message_list.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/widgets/chat_session_drawer.dart';

class _RetryChatRepository implements ChatRepository {
  bool failSessions = true;
  bool failMessages = true;
  int sessionLoads = 0;
  int messageLoads = 0;

  @override
  Future<Result<List<ChatMessage>>> loadMessages(String sessionId) async {
    messageLoads++;
    if (failMessages) return const Left(ServerFailure('offline'));
    return const Right([]);
  }

  @override
  Future<Result<List<ChatSession>>> loadSessions() async {
    sessionLoads++;
    if (failSessions) return const Left(ServerFailure('offline'));
    return Right([
      ChatSession(
        id: 'session-1',
        title: 'Existing chat',
        createdAt: DateTime(2026, 11, 20),
        updatedAt: DateTime(2026, 11, 21),
      ),
    ]);
  }

  @override
  Future<Result<ChatMessage>> addMessage({
    required String sessionId,
    required String role,
    required String content,
    int? matchedFaqId,
  }) async => const Left(ServerFailure('not used'));

  @override
  Future<Result<ChatSession>> createSession() async =>
      const Left(ServerFailure('not used'));

  @override
  Future<Result<void>> deleteSession(String id) async => const Right(null);

  @override
  Future<Result<ChatMessage?>> findAnswer(String userMessage) async =>
      const Right(null);

  @override
  Future<Result<ChatSession?>> findOrCreateTodaySession() async =>
      const Right(null);
}

void main() {
  late _RetryChatRepository repository;

  Future<void> pumpWidget(WidgetTester tester, Widget home) async {
    repository = _RetryChatRepository();
    await tester.pumpWidget(
      ProviderScope(
        retry: (retryCount, error) => null,
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          chatRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('message load failure offers Try again and reloads', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      const Scaffold(
        body: ChatMessageList(sessionId: 'session-1', onSendChip: _noop),
      ),
    );

    expect(find.text("Couldn't load messages"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(repository.messageLoads, 1);

    repository.failMessages = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(repository.messageLoads, 2);
    expect(find.text("Couldn't load messages"), findsNothing);
    expect(find.text('How can I help today?'), findsOneWidget);
  });

  testWidgets('session load failure offers Try again and reloads', (
    tester,
  ) async {
    await pumpWidget(
      tester,
      Scaffold(
        body: ChatSessionDrawer(
          onSessionSelected: (_) {},
          onNewSession: () {},
          onDeleteSession: (_) {},
        ),
      ),
    );

    expect(find.text("Couldn't load sessions"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(repository.sessionLoads, 1);

    repository.failSessions = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(repository.sessionLoads, 2);
    expect(find.text("Couldn't load sessions"), findsNothing);
    expect(find.text('Existing chat'), findsOneWidget);
  });
}

void _noop(String _) {}
