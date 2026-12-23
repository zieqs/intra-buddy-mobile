import 'package:flutter_test/flutter_test.dart';
import 'package:intra_buddy_mobile_v2/src/features/chatbot/domain/match_faq.dart';

const _logbook = FaqEntry(
  id: 1,
  question: 'How do I submit my logbook?',
  answer: 'Mark the week after submitting it through the INTRA portal.',
  keywords: ['logbook', 'submit', 'weekly'],
);

const _deadline = FaqEntry(
  id: 2,
  question: 'When is the internship deadline?',
  answer: 'The placement ends with the semester.',
  keywords: ['deadline', 'last day'],
);

const _sharedLogbookFaqs = <FaqEntry>[
  FaqEntry(
    id: 20,
    question: 'How do I submit my weekly logbook?',
    answer: 'Submit through the IMS portal.',
    keywords: ['logbook', 'submit', 'weekly'],
  ),
  FaqEntry(
    id: 21,
    question: 'What happens if I submit my logbook late?',
    answer: 'Late weeks stay submittable.',
    keywords: ['logbook', 'late', 'missed'],
  ),
  FaqEntry(
    id: 22,
    question: 'Do I submit my logbook inside INTRA Buddy?',
    answer: 'No, use the IMS portal.',
    keywords: ['logbook', 'submit', 'buddy'],
  ),
  FaqEntry(
    id: 23,
    question: 'When are logbook reminders sent?',
    answer: 'The day before each deadline.',
    keywords: ['logbook', 'reminder', 'deadline'],
  ),
];

void main() {
  group('matchFaq', () {
    test('returns null when there are no FAQs', () {
      expect(matchFaq('How do I submit my logbook?', const []), isNull);
    });

    test('prefers the FAQ whose question appears verbatim', () {
      final match = matchFaq(
        'quick one - how do I submit my logbook? thanks',
        const [_deadline, _logbook],
      );

      expect(match, same(_logbook));
    });

    test('matches on a keyword when the wording differs', () {
      final match = matchFaq('I already used the weekly form', const [
        _deadline,
        _logbook,
      ]);

      expect(match, same(_logbook));
    });

    test('matches on shared words longer than three characters', () {
      final match = matchFaq('internship deadline?', const [
        _logbook,
        _deadline,
      ]);

      expect(match, same(_deadline));
    });

    test('is case insensitive', () {
      final match = matchFaq('HOW DO I SUBMIT MY LOGBOOK', const [_logbook]);

      expect(match, same(_logbook));
    });

    test('ignores short words so "how do I" matches nothing', () {
      expect(matchFaq('how do I', const [_logbook, _deadline]), isNull);
    });

    test('picks the strongest match when several could apply', () {
      final match = matchFaq(
        'when is the internship deadline for the logbook?',
        const [_logbook, _deadline],
      );

      expect(match, isNotNull);
      // "deadline" + "internship" outranks the single "logbook" keyword.
      expect(match, same(_deadline));
    });

    test('returns null when nothing overlaps', () {
      expect(
        matchFaq('what is the wifi password', const [_logbook, _deadline]),
        isNull,
      );
    });

    test('ignores a generic keyword such as "time"', () {
      const reminders = FaqEntry(
        id: 3,
        question: 'When are logbook reminders sent?',
        answer: 'Every Sunday at 09:00.',
        keywords: ['reminder', 'notification', 'deadline', 'time'],
      );

      expect(
        matchFaq("What's the time now?", const [reminders, _logbook]),
        isNull,
      );
    });

    test('matches a keyword once the wording is on topic', () {
      const reminders = FaqEntry(
        id: 3,
        question: 'When are logbook reminders sent?',
        answer: 'Every Sunday at 09:00.',
        keywords: ['reminder', 'notification', 'deadline', 'time'],
      );

      expect(
        matchFaq('when are reminders sent?', const [reminders, _logbook]),
        same(reminders),
      );
    });

    test('does not match a keyword inside a longer word', () {
      const late = FaqEntry(
        id: 4,
        question: 'What happens if I submit my logbook late?',
        answer: 'You can still submit it late.',
        keywords: ['late'],
      );

      expect(matchFaq('these are related', const [late]), isNull);
    });

    test('needs more than one weak shared word', () {
      expect(
        matchFaq('tell me about the internship', const [_deadline]),
        isNull,
      );
    });

    test('matches common suffixes of a keyword', () {
      const late = FaqEntry(
        id: 4,
        question: 'What happens if I submit my logbook late?',
        answer: 'You can still submit it late.',
        keywords: ['submitted'],
      );

      expect(matchFaq('I already submitted it', const [late]), same(late));
    });

    test('returns every FAQ tied on a shared topic keyword', () {
      final matches = matchFaqCandidates(
        'Tell me about logbook',
        _sharedLogbookFaqs,
      );

      expect(matches, _sharedLogbookFaqs);
    });

    test('lets a unique intent keyword outrank a shared topic keyword', () {
      final matches = matchFaqCandidates('logbook late', _sharedLogbookFaqs);

      expect(matches, hasLength(1));
      expect(matches.single, same(_sharedLogbookFaqs[1]));
    });

    test('matchFaq keeps returning one FAQ when candidates tie', () {
      final match = matchFaq('Tell me about logbook', _sharedLogbookFaqs);

      expect(match, same(_sharedLogbookFaqs.first));
    });
  });
}
