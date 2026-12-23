import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/data/datasources/chat_remote_datasource.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/data/repositories/chat_repository_impl.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/match_faq.dart';
import 'package:mocktail/mocktail.dart';

class _MockDataSource extends Mock implements ChatRemoteDataSource {}

void main() {
  late _MockDataSource dataSource;
  late ChatRepositoryImpl repository;

  setUp(() {
    dataSource = _MockDataSource();
    repository = ChatRepositoryImpl(dataSource);
  });

  group('findAnswer', () {
    test('returns a greeting without looking up FAQs', () async {
      final result = await repository.findAnswer('Hello!');

      result.fold((failure) => fail(failure.message), (message) {
        expect(message, isNotNull);
        expect(message!.role, 'assistant');
        expect(
          message.content,
          "Hi! I'm Buddy. Ask me about INTRA milestones, logbooks, "
          'deadlines, or documents.',
        );
        expect(message.matchedFaqId, isNull);
      });
      verifyNever(() => dataSource.findAnswerMatches(any()));
    });

    test('returns a thanks reply with no matched FAQ id', () async {
      final result = await repository.findAnswer('Thank you');

      result.fold((failure) => fail(failure.message), (message) {
        expect(
          message!.content,
          "You're welcome! Let me know if you need anything else about INTRA.",
        );
        expect(message.matchedFaqId, isNull);
      });
      verifyNever(() => dataSource.findAnswerMatches(any()));
    });

    test('does not swallow a greeting mixed with a real question', () async {
      when(() => dataSource.findAnswerMatches(any())).thenAnswer(
        (_) async => const [
          FaqEntry(
            id: 7,
            question: 'How do I submit my logbook?',
            answer: 'Mark the week in the app after the portal.',
          ),
        ],
      );

      final result = await repository.findAnswer(
        'Hello, how do I submit my logbook?',
      );

      result.fold((failure) => fail(failure.message), (message) {
        expect(message!.content, 'Mark the week in the app after the portal.');
        expect(message.matchedFaqId, 7);
      });
      verify(
        () =>
            dataSource.findAnswerMatches('Hello, how do I submit my logbook?'),
      ).called(1);
    });

    test('wraps a matched FAQ as an assistant message', () async {
      when(() => dataSource.findAnswerMatches(any())).thenAnswer(
        (_) async => const [
          FaqEntry(
            id: 7,
            question: 'How do I submit my logbook?',
            answer: 'Mark the week in the app after the portal.',
          ),
        ],
      );

      final result = await repository.findAnswer('logbook');

      result.fold((failure) => fail(failure.message), (message) {
        expect(message, isNotNull);
        expect(message!.role, 'assistant');
        expect(message.content, 'Mark the week in the app after the portal.');
        expect(message.matchedFaqId, 7);
      });
      verify(() => dataSource.findAnswerMatches('logbook')).called(1);
    });

    test('asks for clarification when multiple FAQs tie', () async {
      when(() => dataSource.findAnswerMatches(any())).thenAnswer(
        (_) async => const [
          FaqEntry(
            id: 7,
            question: 'How do I submit my weekly logbook?',
            answer: 'Submit through the IMS portal.',
          ),
          FaqEntry(
            id: 8,
            question: 'What happens if I submit my logbook late?',
            answer: 'Late weeks stay submittable.',
          ),
        ],
      );

      final result = await repository.findAnswer('logbook');

      result.fold((failure) => fail(failure.message), (message) {
        expect(message, isNotNull);
        expect(message!.role, 'assistant');
        expect(
          message.content,
          'I found more than one answer for that. Which one do you mean?\n\n'
          '• How do I submit my weekly logbook?\n'
          '• What happens if I submit my logbook late?\n\n'
          'Please ask with a bit more detail.',
        );
        expect(message.matchedFaqId, isNull);
      });
    });

    test('caps clarification options at four questions', () async {
      when(() => dataSource.findAnswerMatches(any())).thenAnswer(
        (_) async => [
          for (var id = 1; id <= 5; id++)
            FaqEntry(
              id: id,
              question: 'Logbook question $id?',
              answer: 'Answer $id',
            ),
        ],
      );

      final result = await repository.findAnswer('logbook');

      result.fold((failure) => fail(failure.message), (message) {
        expect(message!.content, contains('Logbook question 4?'));
        expect(message.content, isNot(contains('Logbook question 5?')));
        expect(message.content, contains('and 1 more'));
      });
    });

    test('returns null when the matcher finds nothing', () async {
      when(
        () => dataSource.findAnswerMatches(any()),
      ).thenAnswer((_) async => const []);

      final result = await repository.findAnswer('wifi password');

      result.fold(
        (failure) => fail(failure.message),
        (message) => expect(message, isNull),
      );
    });

    test('reports a failure when the lookup throws', () async {
      when(
        () => dataSource.findAnswerMatches(any()),
      ).thenThrow(Exception('offline'));

      final result = await repository.findAnswer('logbook');

      expect(result.isLeft(), isTrue);
      result.fold(
        (failure) => expect(failure.message, contains('offline')),
        (_) => fail('expected a failure'),
      );
    });
  });
}
