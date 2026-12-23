/// A published FAQ row, reduced to what the matcher needs.
class FaqEntry {
  const FaqEntry({
    required this.id,
    required this.question,
    required this.answer,
    this.keywords = const [],
  });

  final int id;
  final String question;
  final String answer;
  final List<String> keywords;
}

/// Filler that says nothing about the topic. Excluded from both the overlap
/// score and keyword scoring so "what's the time now?" cannot match a FAQ that
/// happens to list "time" as a keyword.
const _stopWords = {
  'what',
  'whats',
  'when',
  'whens',
  'where',
  'wheres',
  'why',
  'who',
  'whom',
  'whose',
  'how',
  'which',
  'does',
  'did',
  'doing',
  'done',
  'can',
  'could',
  'should',
  'would',
  'will',
  'shall',
  'may',
  'might',
  'must',
  'have',
  'has',
  'had',
  'been',
  'being',
  'your',
  'yours',
  'mine',
  'ours',
  'their',
  'theirs',
  'this',
  'that',
  'these',
  'those',
  'there',
  'here',
  'with',
  'from',
  'about',
  'into',
  'over',
  'under',
  'then',
  'than',
  'them',
  'they',
  'she',
  'him',
  'her',
  'its',
  'please',
  'thanks',
  'thank',
  'hello',
  'hey',
  'just',
  'also',
  'very',
  'really',
  'actually',
  'basically',
  'some',
  'any',
  'all',
  'tell',
  'know',
  'want',
  'need',
  'time',
  'times',
  'now',
  'today',
  'tomorrow',
  'yesterday',
  'thing',
  'things',
  'something',
  'anything',
  'everything',
};

/// Picks the best FAQ candidates for [message].
///
/// Scoring:
/// - +10 when the message contains the whole question,
/// - keyword points weighted by how many FAQs use that keyword:
///   `ceil(5 / frequency)` so shared topic tags matter less than unique intent
///   keywords,
/// - +1 per shared meaningful word longer than three characters.
///
/// All FAQs tied at the highest score >= 2 are returned. One result is a
/// confident match; multiple results mean the student needs to clarify.
List<FaqEntry> matchFaqCandidates(String message, List<FaqEntry> faqs) {
  if (faqs.isEmpty) return const [];

  final normalized = message.toLowerCase();
  final userWords = _meaningfulWords(normalized);
  final keywordFrequencies = _keywordFrequencies(faqs);

  var bestScore = 0;
  final matches = <FaqEntry>[];

  for (final faq in faqs) {
    final question = faq.question.toLowerCase();
    var score = 0;

    if (normalized.contains(question)) score += 10;

    final seenKeywords = <String>{};
    for (final keyword in faq.keywords) {
      final key = keyword.trim().toLowerCase();
      if (!_isTopicKeyword(key) || !seenKeywords.add(key)) continue;
      if (!_mentions(normalized, key)) continue;
      score += _keywordWeight(keywordFrequencies[key] ?? 1);
    }

    score += userWords.intersection(_meaningfulWords(question)).length;

    if (score < 2) continue;
    if (score > bestScore) {
      bestScore = score;
      matches
        ..clear()
        ..add(faq);
    } else if (score == bestScore) {
      matches.add(faq);
    }
  }

  return matches;
}

int _keywordWeight(int frequency) => (5 / frequency).ceil();

Map<String, int> _keywordFrequencies(List<FaqEntry> faqs) {
  final frequencies = <String, int>{};
  for (final faq in faqs) {
    final keywords = <String>{};
    for (final keyword in faq.keywords) {
      final normalized = keyword.trim().toLowerCase();
      if (_isTopicKeyword(normalized)) keywords.add(normalized);
    }
    for (final keyword in keywords) {
      frequencies[keyword] = (frequencies[keyword] ?? 0) + 1;
    }
  }
  return frequencies;
}

/// Returns the first candidate for [message], or null when nothing matches.
///
/// Prefer [matchFaqCandidates] when the caller can ask the student to clarify
/// between tied matches.
FaqEntry? matchFaq(String message, List<FaqEntry> faqs) {
  final matches = matchFaqCandidates(message, faqs);
  return matches.isEmpty ? null : matches.first;
}

/// Whether [keyword] carries a topic at all. Short and filler keywords such as
/// "time" are data mistakes that would otherwise match almost any question.
bool _isTopicKeyword(String keyword) {
  final normalized = keyword.trim().toLowerCase();
  return normalized.length > 3 && !_stopWords.contains(normalized);
}

/// True when [keyword] appears in [text] as a word, allowing common suffixes
/// ("reminder" → "reminders", "submit" → "submitted") but not substrings
/// inside other words ("late" must not match "related").
bool _mentions(String text, String keyword) {
  final normalized = keyword.trim().toLowerCase();
  final suffix = normalized.length > 3 ? r'\w{0,3}' : r's?';
  return RegExp('\\b${RegExp.escape(normalized)}$suffix\\b').hasMatch(text);
}

Set<String> _meaningfulWords(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((word) => word.length > 3 && !_stopWords.contains(word))
    .toSet();
