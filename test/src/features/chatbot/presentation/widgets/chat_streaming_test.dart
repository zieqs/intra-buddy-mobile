import 'dart:async';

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

class _StreamingChatController extends ChatController {
  @override
  ChatProcessingState build() => const ChatProcessingState(
    phase: ChatProcessingPhase.streaming,
    sessionId: 'session-1',
    fullContent: 'Hello',
  );
}

class _FakeChatRepository implements ChatRepository {
  final assistantGate = Completer<void>();
  final List<String> assistantReplies = [];

  @override
  Future<Result<ChatMessage>> addMessage({
    required String sessionId,
    required String role,
    required String content,
    int? matchedFaqId,
  }) async {
    if (role == 'assistant') {
      await assistantGate.future;
      assistantReplies.add(content);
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
  Future<Result<List<ChatMessage>>> loadMessages(String sessionId) async =>
      const Right([]);

  @override
  Future<Result<List<ChatSession>>> loadSessions() async => const Right([]);

  @override
  Future<Result<ChatSession>> createSession() async =>
      const Left(ServerFailure('unused'));

  @override
  Future<Result<void>> deleteSession(String id) async => const Right(null);

  @override
  Future<Result<ChatSession?>> findOrCreateTodaySession() async =>
      const Right(null);
}

void main() {
  testWidgets('starts streaming when mounted while already streaming', (
    tester,
  ) async {
    final repository = _FakeChatRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authUserIdProvider.overrideWithValue('student-1'),
          chatRepositoryProvider.overrideWithValue(repository),
          chatControllerProvider.overrideWith(_StreamingChatController.new),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            body: ChatMessageList(sessionId: 'session-1', onSendChip: _noop),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Hello'), findsOneWidget);

    repository.assistantGate.complete();
    await tester.pump();
    await tester.pump();
  });
}

void _noop(String _) {}
