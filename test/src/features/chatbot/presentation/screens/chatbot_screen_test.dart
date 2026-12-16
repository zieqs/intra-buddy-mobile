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
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/screens/chatbot_screen.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/widgets/chat_composer.dart';

class _FailingSessions extends SessionsNotifier {
  @override
  Future<List<ChatSession>> build() async => throw Exception('offline');
}

class _ScreenChatRepository implements ChatRepository {
  _ScreenChatRepository({List<ChatSession>? sessions})
    : sessions = sessions ?? [session('existing-session', 'Existing chat')];

  static ChatSession session(String id, String? title) => ChatSession(
    id: id,
    title: title,
    createdAt: DateTime(2026, 11, 20),
    updatedAt: DateTime(2026, 11, 21),
  );

  List<ChatSession> sessions;
  bool failUserAdd = false;
  bool failDelete = false;
  int createCalls = 0;
  int deleteCalls = 0;
  final List<String> loadedMessageSessions = [];

  @override
  Future<Result<List<ChatMessage>>> loadMessages(String sessionId) async {
    loadedMessageSessions.add(sessionId);
    return const Right([]);
  }

  @override
  Future<Result<List<ChatSession>>> loadSessions() async => Right(sessions);

  @override
  Future<Result<ChatMessage>> addMessage({
    required String sessionId,
    required String role,
    required String content,
    int? matchedFaqId,
  }) async {
    if (role == 'user' && failUserAdd) {
      return const Left(ServerFailure('offline'));
    }
    return Right(
      ChatMessage(
        id: 1,
        sessionId: sessionId,
        role: role,
        content: content,
        createdAt: DateTime(2026, 11, 21),
      ),
    );
  }

  @override
  Future<Result<ChatMessage?>> findAnswer(String userMessage) async =>
      const Right(null);

  @override
  Future<Result<ChatSession>> createSession() async {
    createCalls++;
    final created = session('new-session-$createCalls', null);
    sessions = [created, ...sessions];
    return Right(created);
  }

  @override
  Future<Result<void>> deleteSession(String id) async {
    deleteCalls++;
    if (failDelete) return const Left(ServerFailure('offline'));
    sessions = sessions.where((s) => s.id != id).toList();
    return const Right(null);
  }

  @override
  Future<Result<ChatSession?>> findOrCreateTodaySession() async {
    if (sessions.isNotEmpty) return Right(sessions.first);
    final created = await createSession();
    return created.fold(
      (failure) => Left<Failure, ChatSession?>(failure),
      (session) => Right<Failure, ChatSession?>(session),
    );
  }
}

Future<_ScreenChatRepository> _pumpChatScreen(
  WidgetTester tester, {
  _ScreenChatRepository? repository,
}) async {
  final repo = repository ?? _ScreenChatRepository();
  await tester.pumpWidget(
    ProviderScope(
      retry: (retryCount, error) => null,
      overrides: [
        authUserIdProvider.overrideWithValue('student-1'),
        chatRepositoryProvider.overrideWithValue(repo),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const ChatbotScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  testWidgets('shows a retry instead of spinning when sessions fail', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        retry: (retryCount, error) => null,
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          sessionsProvider.overrideWith(_FailingSessions.new),
        ],
        child: const MaterialApp(home: ChatbotScreen()),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text("Couldn't start a chat"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('New Chat works on an existing session loaded from history', (
    tester,
  ) async {
    final repository = await _pumpChatScreen(tester);

    await tester.tap(find.byTooltip('New Chat').first);
    await tester.pumpAndSettle();

    expect(repository.createCalls, 1);
    expect(
      find.text('Send a message first to start a new session'),
      findsNothing,
    );
    expect(repository.loadedMessageSessions, contains('new-session-1'));
  });

  testWidgets('shows an error and leaves idle when sending fails', (
    tester,
  ) async {
    final repository = _ScreenChatRepository()..failUserAdd = true;
    await _pumpChatScreen(tester, repository: repository);

    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'Ask about INTRA...',
      ),
      'Hello',
    );
    await tester.pump();
    await tester.tap(find.byKey(ChatComposer.sendButtonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text(
        "Couldn't send your message. Check your connection and try again.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('deleting the last session creates a fresh one', (tester) async {
    final repository = await _pumpChatScreen(tester);

    await tester.tap(find.byIcon(Icons.dehaze));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 1);
    expect(repository.createCalls, 1);
    expect(repository.loadedMessageSessions, contains('new-session-1'));
  });

  testWidgets('reports a failed session delete and keeps the session', (
    tester,
  ) async {
    final repository = _ScreenChatRepository()..failDelete = true;
    await _pumpChatScreen(tester, repository: repository);

    await tester.tap(find.byIcon(Icons.dehaze));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(
      find.text("Couldn't delete the chat session. Please try again."),
      findsOneWidget,
    );
    expect(repository.createCalls, 0);
  });
}
