/// Canned replies for simple conversational messages that should not be stored
/// as FAQ keywords.
const _greetingReply =
    "Hi! I'm Buddy. Ask me about INTRA milestones, logbooks, deadlines, or "
    'documents.';
const _thanksReply =
    "You're welcome! Let me know if you need anything else about INTRA.";
const _goodbyeReply = 'Goodbye! Good luck with your INTRA.';
const _helpReply =
    "I can answer common INTRA questions from your coordinator's FAQ list. "
    'Ask about logbooks, deadlines, documents, or milestones.';
const _acknowledgementReply =
    'Got it. Ask me anytime if you have another INTRA question.';

const _greetings = {
  'hi',
  'hello',
  'hey',
  'hi there',
  'hello there',
  'hey there',
  'good morning',
  'good afternoon',
  'good evening',
  'assalamualaikum',
  'salam',
  'hi buddy',
  'hello buddy',
  'hey buddy',
  'hi bot',
  'hello bot',
  'hey bot',
};

const _thanks = {
  'thanks',
  'thank you',
  'thank u',
  'tq',
  'thx',
  'ty',
  'thanks a lot',
  'thanks so much',
  'thanks very much',
  'thank you so much',
  'thank you very much',
  'appreciate it',
  'i appreciate it',
  'ok thanks',
  'okay thanks',
  'ok thank you',
  'okay thank you',
};

const _goodbyes = {
  'bye',
  'goodbye',
  'good bye',
  'bye bye',
  'see you',
  'see ya',
  'take care',
};

const _helpPhrases = {
  'help',
  'what can you do',
  'what do you do',
  'who are you',
  'what are you',
  'how can you help',
  'how can i use this',
  'what can i ask',
};

const _acknowledgements = {
  'ok',
  'okay',
  'alright',
  'got it',
  'i see',
  'understood',
  'cool',
  'nice',
  'great',
  'noted',
};

/// Returns a canned reply when the whole [message] is a greeting, thanks,
/// goodbye, capability question, or acknowledgement.
///
/// Mixed messages such as “Hello, how do I submit my logbook?” return null so
/// they can continue through FAQ matching.
String? smallTalkReply(String message) {
  final normalized = _normalize(message);
  if (normalized.isEmpty) return null;

  if (_thanks.contains(normalized)) return _thanksReply;
  if (_greetings.contains(normalized)) return _greetingReply;
  if (_goodbyes.contains(normalized)) return _goodbyeReply;
  if (_helpPhrases.contains(normalized)) return _helpReply;
  if (_acknowledgements.contains(normalized)) return _acknowledgementReply;
  return null;
}

String _normalize(String message) => message
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();
