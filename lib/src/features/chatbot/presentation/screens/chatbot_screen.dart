import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/utils/app_logger.dart';
import '../../domain/entities/chat_session.dart';
import '../providers/chat_controller.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_message_list.dart';
import '../widgets/chat_session_drawer.dart';

class ChatbotScreen extends ConsumerStatefulWidget {
  const ChatbotScreen({super.key});

  @override
  ConsumerState<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends ConsumerState<ChatbotScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _messageCtrl = TextEditingController();
  String? _currentSessionId;
  final _sessionsWithActivity = <String>{};
  bool _initializing = true;
  Object? _initError;

  @override
  void initState() {
    super.initState();
    _initSession();
  }

  @override
  void dispose() {
    _messageCtrl.dispose();
    super.dispose();
  }

  Future<void> _initSession() async {
    if (mounted) {
      setState(() {
        _initializing = true;
        _initError = null;
      });
    }

    try {
      final sessions = await ref.read(sessionsProvider.future);
      if (!mounted) return;

      if (sessions.isNotEmpty) {
        // Sessions from history already have their own lifecycle; New Chat is
        // allowed from them without sending a message first in this app run.
        _sessionsWithActivity.addAll(sessions.map((s) => s.id));
        setState(() {
          _currentSessionId = sessions.first.id;
          _initializing = false;
        });
        return;
      }

      final id = await ref
          .read(sessionsProvider.notifier)
          .findOrCreateSession();
      if (!mounted) return;
      setState(() {
        _currentSessionId = id;
        _initializing = false;
      });
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Could not start a chat session',
        error: error,
        stackTrace: stackTrace,
      );
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initError = error;
      });
    }
  }

  void _retrySession() {
    ref.invalidate(sessionsProvider);
    _initSession();
  }

  Future<void> _createNewSession() async {
    if (_currentSessionId != null &&
        !_sessionsWithActivity.contains(_currentSessionId)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Send a message first to start a new session'),
        ),
      );
      return;
    }

    ref.read(chatControllerProvider.notifier).cancel();
    await _createSession();
  }

  Future<void> _createSession() async {
    try {
      final id = await ref.read(sessionsProvider.notifier).createNewSession();
      if (mounted) setState(() => _currentSessionId = id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to create new session')),
        );
      }
    }
  }

  void _switchSession(String sessionId) {
    ref.read(chatControllerProvider.notifier).cancel();
    setState(() => _currentSessionId = sessionId);
    Navigator.pop(context);
  }

  Future<void> _deleteSession(String sessionId) async {
    ref.read(chatControllerProvider.notifier).cancel();
    final deleted = await ref
        .read(sessionsProvider.notifier)
        .deleteSession(sessionId);
    if (!mounted) return;
    if (!deleted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Couldn't delete the chat session. Please try again."),
        ),
      );
      return;
    }
    if (_currentSessionId == sessionId) {
      List<ChatSession> remaining;
      try {
        remaining = await ref.read(sessionsProvider.future);
      } catch (_) {
        remaining = const [];
      }
      if (!mounted) return;
      if (remaining.isNotEmpty) {
        setState(() => _currentSessionId = remaining.first.id);
      } else {
        setState(() => _currentSessionId = null);
        await _createSession();
      }
    }
  }

  void _sendMessage() {
    final text = _messageCtrl.text.trim();
    if (text.isEmpty || _currentSessionId == null) return;

    _sessionsWithActivity.add(_currentSessionId!);
    ref
        .read(chatControllerProvider.notifier)
        .sendMessage(sessionId: _currentSessionId!, content: text);
    _messageCtrl.clear();
  }

  void _stopProcessing() {
    ref.read(chatControllerProvider.notifier).stopStreaming();
  }

  void _sendChipMessage(String text) {
    if (_currentSessionId == null) return;
    _messageCtrl.text = text;
    _sendMessage();
  }

  @override
  Widget build(BuildContext context) {
    final procState = ref.watch(chatControllerProvider);

    ref.listen(chatControllerProvider, (previous, next) {
      final error = next.errorMessage;
      if (error != null && error != previous?.errorMessage) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error)));
      }
    });

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        title: const Text('Buddy'),
        leading: IconButton(
          icon: const Icon(Icons.dehaze),
          tooltip: 'Chat History',
          onPressed: () => _scaffoldKey.currentState?.openDrawer(),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New Chat',
            onPressed: _createNewSession,
          ),
        ],
      ),
      drawer: ChatSessionDrawer(
        currentSessionId: _currentSessionId,
        onSessionSelected: _switchSession,
        onNewSession: _createNewSession,
        onDeleteSession: _deleteSession,
      ),
      body: Column(
        children: [
          Expanded(
            child: _currentSessionId == null
                ? _buildSessionGate()
                : ChatMessageList(
                    sessionId: _currentSessionId!,
                    onSendChip: _sendChipMessage,
                  ),
          ),
          ChatComposer(
            controller: _messageCtrl,
            isProcessing: procState.phase != ChatProcessingPhase.idle,
            onSend: _sendMessage,
            onStop: _stopProcessing,
          ),
        ],
      ),
    );
  }

  Widget _buildSessionGate() {
    if (_initializing) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_initError == null) {
      return const SizedBox.shrink();
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              "Couldn't start a chat",
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Check your connection and try again.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _retrySession,
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
