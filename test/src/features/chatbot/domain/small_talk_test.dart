import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/small_talk.dart';

void main() {
  group('smallTalkReply', () {
    test('greets with case, punctuation and emoji tolerance', () {
      const expected =
          "Hi! I'm Buddy. Ask me about INTRA milestones, logbooks, "
          'deadlines, or documents.';
      for (final message in ['Hello', 'HELLO!', 'hi', 'Good morning 👋']) {
        expect(smallTalkReply(message), expected, reason: message);
      }
    });

    test('thanks the student', () {
      const expected =
          "You're welcome! Let me know if you need anything else about INTRA.";
      for (final message in ['Thank you', 'thanks!', 'TQ', 'thanks a lot']) {
        expect(smallTalkReply(message), expected, reason: message);
      }
    });

    test('says goodbye', () {
      const expected = 'Goodbye! Good luck with your INTRA.';
      for (final message in ['bye', 'Goodbye!', 'see you']) {
        expect(smallTalkReply(message), expected, reason: message);
      }
    });

    test('explains what it can help with', () {
      const expected =
          'I can answer common INTRA questions from your coordinator\'s FAQ '
          'list. Ask about logbooks, deadlines, documents, or milestones.';
      for (final message in ['help', 'What can you do?', 'who are you']) {
        expect(smallTalkReply(message), expected, reason: message);
      }
    });

    test('acknowledges simple confirmations', () {
      const expected =
          'Got it. Ask me anytime if you have another INTRA question.';
      for (final message in ['ok', 'Okay!', 'got it']) {
        expect(smallTalkReply(message), expected, reason: message);
      }
    });

    test('does not swallow a greeting mixed with a real question', () {
      expect(smallTalkReply('Hello, how do I submit my logbook?'), isNull);
    });

    test('returns null for unrelated or empty messages', () {
      expect(smallTalkReply('logbook'), isNull);
      expect(smallTalkReply(''), isNull);
      expect(smallTalkReply('   ...'), isNull);
    });
  });
}
