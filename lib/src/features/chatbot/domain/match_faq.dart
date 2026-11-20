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

/// Picks the best FAQ for [message], or null when nothing is close enough.
///
/// Scoring:
/// - +10 when the message contains the whole question,
/// - +5 per keyword found in the message as a whole word,
/// - +1 per shared meaningful word longer than three characters.
///
/// Short words, filler words and generic keywords are ignored, and a score of
/// one is not enough to win, so a single weak hit falls through to the
/// assistant instead of returning an unrelated FAQ.
FaqEntry? matchFaq(String message, List<FaqEntry> faqs) {
  final normalized = message.toLowerCase();
  final userWords = _meaningfulWords(normalized);

  FaqEntry? bestMatch;
  var bestScore = 0;

  for (final faq in faqs) {
    final question = faq.question.toLowerCase();
    var score = 0;

    if (normalized.contains(question)) score += 10;

    for (final keyword in faq.keywords) {
      if (!_isTopicKeyword(keyword)) continue;
      if (_mentions(normalized, keyword)) score += 5;
    }

    score += userWords.intersection(_meaningfulWords(question)).length;

    if (score > bestScore) {
      bestScore = score;
      bestMatch = faq;
    }
  }

  return bestScore >= 2 ? bestMatch : null;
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
