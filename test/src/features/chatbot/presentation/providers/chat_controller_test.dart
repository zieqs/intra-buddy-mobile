import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/errors/failures.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/entities/chat_message.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/entities/chat_session.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/repositories/chat_repository.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/providers/chat_controller.dart';

class _FakeChatRepository implements ChatRepository {
  _FakeChatRepository({this.answer, this.answerFailure});

  ChatMessage? answer;
  Failure? answerFailure;
  bool failUserAdd = false;
  bool failAssistantAdd = false;
  bool failDelete = false;
  Completer<void>? userAddGate;
  Completer<void>? assistantAddGate;
  int findAnswerCalls = 0;
  int createSessionCalls = 0;
  int loadSessionsCalls = 0;
  int deleteSessionCalls = 0;
  List<ChatSession> sessions = [];
  final List<({String role, String content, int? matchedFaqId})> added = [];

  @override
  Future<Result<ChatMessage>> addMessage({
    required String sessionId,
    required String role,
    required String content,
    int? matchedFaqId,
  }) async {
    added.add((role: role, content: content, matchedFaqId: matchedFaqId));
    if (role == 'user') {
      final gate = userAddGate;
      if (gate != null) await gate.future;
      if (failUserAdd) return const Left(ServerFailure('offline'));
    } else {
      final gate = assistantAddGate;
      if (gate != null) await gate.future;
      if (failAssistantAdd) return const Left(ServerFailure('offline'));
    }
    return Right(
      ChatMessage(
        id: added.length,
        sessionId: sessionId,
        role: role,
        content: content,
        createdAt: DateTime(2026, 1, 1),
      ),
    );
  }

  @override
  Future<Result<ChatMessage?>> findAnswer(String userMessage) async {
    findAnswerCalls++;
    if (answerFailure != null) return Left(answerFailure!);
    return Right(answer);
  }

  @override
  Future<Result<List<ChatMessage>>> loadMessages(String sessionId) async =>
      const Right([]);

  @override
  Future<Result<List<ChatSession>>> loadSessions() async {
    loadSessionsCalls++;
    return Right(sessions);
  }

  @override
  Future<Result<ChatSession>> createSession() async {
    createSessionCalls++;
    final session = ChatSession(
      id: 'new-session-${sessions.length + 1}',
      title: null,
      createdAt: DateTime(2026, 11, 21),
      updatedAt: DateTime(2026, 11, 21),
    );
    sessions = [session, ...sessions];
    return Right(session);
  }

  @override
  Future<Result<void>> deleteSession(String id) async {
    deleteSessionCalls++;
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

ChatMessage _answer(String content) => ChatMessage(
  id: 99,
  sessionId: '',
  role: 'assistant',
  content: content,
  matchedFaqId: 3,
  createdAt: DateTime(2026, 1, 1),
);

ProviderContainer _container(_FakeChatRepository repository) {
  return ProviderContainer(
    overrides: [
      authUserIdProvider.overrideWithValue('student-1'),
      chatRepositoryProvider.overrideWithValue(repository),
    ],
  );
}

final authUserProvider = NotifierProvider<_AuthUserNotifier, String?>(
  _AuthUserNotifier.new,
);

class _AuthUserNotifier extends Notifier<String?> {
  @override
  String? build() => 'student-1';

  void setUser(String? id) => state = id;
}

void main() {
  group('ChatController', () {
    test('writes the user message, thinks, then streams the FAQ answer', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(
          answer: _answer('Submit it through the portal first.'),
        );
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(
          sessionId: 'session-1',
          content: 'How do I submit my logbook?',
        );
        async.flushMicrotasks();

        expect(repository.added.single.role, 'user');
        expect(
          container.read(chatControllerProvider).phase,
          ChatProcessingPhase.thinking,
        );

        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        final state = container.read(chatControllerProvider);
        expect(state.phase, ChatProcessingPhase.streaming);
        expect(state.fullContent, 'Submit it through the portal first.');
      });
    });

    test('falls back to the coordinator message when the lookup fails', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(
          answerFailure: const ServerFailure('offline'),
        );
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'anything');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        final state = container.read(chatControllerProvider);
        expect(state.phase, ChatProcessingPhase.streaming);
        expect(state.fullContent, contains("couldn't find an answer"));
      });
    });

    test('stores the streamed answer once streaming completes', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        controller.completeStreaming();
        async.flushMicrotasks();

        expect(repository.added.last.role, 'assistant');
        expect(repository.added.last.content, 'Answer');
        expect(
          container.read(chatControllerProvider).phase,
          ChatProcessingPhase.idle,
        );
      });
    });

    test('ignores a second send while the first is still thinking', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'first');
        async.flushMicrotasks();
        controller.sendMessage(sessionId: 'session-1', content: 'second');
        async.flushMicrotasks();

        expect(repository.added, hasLength(1));
        expect(repository.added.single.content, 'first');
        async.elapse(const Duration(seconds: 2));
      });
    });

    test('still answers after the signed-in account changes', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = ProviderContainer(
          overrides: [
            authUserIdProvider.overrideWith(
              (ref) => ref.watch(authUserProvider),
            ),
            chatRepositoryProvider.overrideWithValue(repository),
          ],
        );
        addTearDown(container.dispose);
        container.listen(chatControllerProvider, (_, _) {});

        container.read(authUserProvider.notifier).setUser('student-2');
        async.flushMicrotasks();
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        expect(
          container.read(chatControllerProvider).phase,
          ChatProcessingPhase.streaming,
        );
        expect(container.read(chatControllerProvider).fullContent, 'Answer');
      });
    });

    test('stopping while thinking leaves the conversation untouched', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        controller.stopStreaming();

        expect(
          container.read(chatControllerProvider).phase,
          ChatProcessingPhase.idle,
        );

        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        expect(repository.added.where((m) => m.role == 'assistant'), isEmpty);
      });
    });

    test('ignores a second send before the first write completes', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final gate = Completer<void>();
        repository.userAddGate = gate;
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'first');
        controller.sendMessage(sessionId: 'session-1', content: 'second');
        gate.complete();
        async.flushMicrotasks();

        expect(repository.added, hasLength(1));
        expect(repository.added.single.content, 'first');
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
      });
    });

    test('does not start an answer when the user message fails', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'))
          ..failUserAdd = true;
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        expect(repository.findAnswerCalls, 0);
        expect(
          container.read(chatControllerProvider).phase,
          ChatProcessingPhase.idle,
        );
        expect(repository.added.where((m) => m.role == 'assistant'), isEmpty);
      });
    });

    test('does not persist the reply twice when completion races', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();

        final gate = Completer<void>();
        repository.assistantAddGate = gate;
        controller.completeStreaming();
        controller.completeStreaming();
        gate.complete();
        async.flushMicrotasks();

        expect(
          repository.added.where((m) => m.role == 'assistant'),
          hasLength(1),
        );
      });
    });

    test('reports an error when the assistant reply fails to save', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        repository.failAssistantAdd = true;
        controller.completeStreaming();
        async.flushMicrotasks();

        final state = container.read(chatControllerProvider);
        expect(state.phase, ChatProcessingPhase.idle);
        expect(state.errorMessage, contains("Couldn't save the reply"));
      });
    });

    test('persists the matched FAQ id with the assistant reply', () {
      fakeAsync((async) {
        final repository = _FakeChatRepository(answer: _answer('Answer'));
        final container = _container(repository);
        addTearDown(container.dispose);
        final controller = container.read(chatControllerProvider.notifier);

        controller.sendMessage(sessionId: 'session-1', content: 'question');
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        controller.completeStreaming();
        async.flushMicrotasks();

        expect(repository.added.last.matchedFaqId, 3);
      });
    });

    test('creating the first session refreshes the session list', () async {
      final repository = _FakeChatRepository();
      final container = _container(repository);
      addTearDown(container.dispose);
      container.listen(sessionsProvider, (_, _) {});
      expect(await container.read(sessionsProvider.future), isEmpty);
      expect(repository.loadSessionsCalls, 1);

      final id = await container
          .read(sessionsProvider.notifier)
          .findOrCreateSession();

      expect(id, 'new-session-1');
      final sessions = await container.read(sessionsProvider.future);
      expect(sessions.single.id, 'new-session-1');
      expect(repository.loadSessionsCalls, 2);
    });

    test('deleteSession reports failure and keeps the sessions', () async {
      final repository = _FakeChatRepository()
        ..failDelete = true
        ..sessions = [
          ChatSession(
            id: 'session-1',
            title: 'Existing chat',
            createdAt: DateTime(2026, 11, 20),
            updatedAt: DateTime(2026, 11, 21),
          ),
        ];
      final container = _container(repository);
      addTearDown(container.dispose);
      container.listen(sessionsProvider, (_, _) {});
      await container.read(sessionsProvider.future);

      final deleted =
          await (container.read(sessionsProvider.notifier) as dynamic)
                  .deleteSession('session-1')
              as bool?;

      expect(deleted, isFalse);
      final sessions = await container.read(sessionsProvider.future);
      expect(sessions.single.id, 'session-1');
    });
  });
}
