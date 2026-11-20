import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/core/providers/auth_state_provider.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/entities/chat_session.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/providers/chat_controller.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/presentation/screens/chatbot_screen.dart';

class _FailingSessions extends SessionsNotifier {
  @override
  Future<List<ChatSession>> build() async => throw Exception('offline');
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
}
