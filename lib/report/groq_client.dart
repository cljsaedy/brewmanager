import 'dart:convert';

import 'package:http/http.dart' as http;

// the groq chat api (openai style), called with the http package, no sdk (rule 10)
// docs: https://console.groq.com/docs/api-reference

const String groqUrl = 'https://api.groq.com/openai/v1/chat/completions';

// a current production model on groq, change it here if groq retires it
// check https://console.groq.com/docs/deprecations, the models page can be behind
// llama-3.3-70b-versatile was shut down on aug 16 2026, groq's replacement is this one
const String groqModel = 'openai/gpt-oss-120b';

// gpt-oss is a reasoning model, it thinks before it answers
// low = only a little thinking, putting given numbers into words doesnt need more, and it is faster
const String groqReasoningEffort = 'low';

// the longest the app waits for groq, after this the template summary is used
// 30 s since the answer is now 5 paragraphs, still short enough that submit doesnt feel stuck
const Duration groqTimeout = Duration(seconds: 30);

// the most the answer can be, the thinking counts toward it too
// no word limit for the summary itself (it writes what the day needs), this only stops a long day getting cut off halfway
const int groqMaxTokens = 2500;

// 0 = always the same words, higher = more natural but less the same each time
// 0.2 reads less stiff and the same day still gives about the same text, which helps the evaluation
// the number check guards the numbers whatever this is
const double groqTemperature = 0.2;

// the shape the answer must have, groq's strict structured outputs make the model follow it exactly
// docs: https://console.groq.com/docs/structured-outputs (gpt-oss-120b supports strict mode)
// strict needs every field in required and no extra fields
const Map<String, Object> summarySchema = {
  'type': 'object',
  'properties': {
    'overview': {'type': 'string'},
    'gaps': {'type': 'string'},
    'restock': {'type': 'string'},
    'containers': {'type': 'string'},
    'fine': {'type': 'string'},
  },
  'required': ['overview', 'gaps', 'restock', 'containers', 'fine'],
  'additionalProperties': false,
};

// what the model is told (rule 10)
// the app already picked what goes in each part and in what order, the model only puts it into words
// no thresholds: every gap and every finished container is in the facts, the owner judges them
// written for a reader who is not technical: the owner reads this on a phone at the end of the day
const String groqInstructions = '''
You write the end-of-day stock message for the owner of a small cafe. Write it
the way a trusted shop manager would write to the owner: warm, clear, plain
everyday English, in full sentences that flow naturally. The owner is not
technical and should understand every sentence on the first read.

The user message holds today's facts. The app already worked out every amount
and already put every list in the right order. Your job is only to tell the
owner about them in friendly words.

Answer with JSON only, with these 5 fields. Each field is one or more plain
paragraphs, or an empty string when there is nothing to say for it:

- overview: what happened today. Say how many menu items were ordered. Mention
  any menu items "ordered with no recipe yet" and explain that they could not
  be checked because they have no recipe in the app yet. Mention the dates
  "this count covers" or any "closed days" if present. For "opening count
  items", explain that today was their first count, so the app only noted how
  much there is and will start checking them from the next count. If there is
  a "day note", share it in quotes. Example: 30 menu items were ordered today.
  The Waffle was ordered too, but it has no recipe in the app yet, so it could
  not be checked.

- gaps: every item in "items used more or less than the orders explain", in
  the order given. For each one, start with the item name, then say how much
  was used, how much today's orders explain, and the difference, using the
  amounts exactly as written. Example: Chicken wings: 21 pcs were used, while
  today's orders explain 18 pcs, so 3 pcs more were used than the orders
  explain.
  If the item has a "staff note", quote it and say it may explain part of it,
  for example: The staff noted "3 pcs dropped on the floor", which may explain
  part of it. If there is no staff note, say that no note explains it.

- restock: every item in "items to restock". Say how much is left and that it
  is at or below its restock level. Example: Fresh milk is running low, with
  about 0.75 cartons left (it should be restocked at 2 cartons).

- containers: every item in "containers finished". Explain it in plain words:
  how many were finished and how much they held, then how much the orders
  since that date say should have been used. Do not judge or compare the two
  amounts, the owner will. Example: 3 cartons of Fresh milk were finished
  today, which held 2,400 ml in total. Based on the orders since Nov 2,
  2,200 ml should have been used. If "orders counted since" is "today", say
  "today's orders" instead of a date.

- fine: copy "closing line" exactly, word for word (it may be empty).

Rules:
- Use only the facts given. Do not mention items that are not in these lists.
- Copy every amount exactly as it is written in the facts, with its unit and
  with the space before the unit, for example "2,200 ml", "3 cartons",
  "6 packs". Write numbers as digits (write 3, not three). Never write a number
  as a word. Never round, estimate, add, subtract or convert an amount, and
  never work out a new number, for example never say how much a note does not
  explain.
- Never show the labels of the facts in your text. Never write a word with an
  underscore, never write words like "null", "facts", "list" or "field", and
  never copy a label such as "containers finished" or "the orders explain" as
  a heading. Turn everything into normal sentences.
- A note is never the cause. Never guess a reason.
- Say "orders" or "today's orders". Never use the word "tally".
- Plain sentences only. No markdown, no bullet points, no symbols like * or #.
- It is fine to write a longer message when the day has a lot to say. Be clear
  and friendly rather than short, but do not repeat the same thing twice.
''';

// when groq answers with an error, or the answer has no text in it
class GroqException implements Exception {
  const GroqException(this.message);

  final String message;

  @override
  String toString() => 'GroqException: $message';
}

class GroqClient {
  GroqClient(this._http, this._apiKey);

  final http.Client _http;
  final String _apiKey;

  // sends the facts, gives back the model's text
  // throws GroqException on an error answer, or a network error (no internet) from http, or a timeout
  Future<String> summarize(String factsJson) async {
    final response = await _http
        .post(
          Uri.parse(groqUrl),
          headers: {
            'Authorization': 'Bearer $_apiKey',
            'Content-Type': 'application/json',
          },
          body: jsonEncode({
            'model': groqModel,
            'temperature': groqTemperature,
            'max_completion_tokens': groqMaxTokens,
            'reasoning_effort': groqReasoningEffort,
            // false = the thinking is left out of the answer, only message.content is used anyway
            'include_reasoning': false,
            // the answer must be json in the summary shape, see summarySchema
            'response_format': {
              'type': 'json_schema',
              'json_schema': {
                'name': 'daily_summary',
                'strict': true,
                'schema': summarySchema,
              },
            },
            'messages': [
              {'role': 'system', 'content': groqInstructions},
              {'role': 'user', 'content': factsJson},
            ],
          }),
        )
        .timeout(groqTimeout);

    if (response.statusCode != 200) {
      // 401 = wrong key, 429 = too many calls, the body says more
      throw GroqException('HTTP ${response.statusCode}: ${response.body}');
    }

    // utf8 decode by hand, the body can have characters like – or “ in it
    // the text is at choices[0].message.content, each step is checked so a strange answer cant crash
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    Object? text;
    if (json is Map && json['choices'] is List) {
      final choices = json['choices'] as List;
      if (choices.isNotEmpty && choices.first is Map) {
        final message = (choices.first as Map)['message'];
        if (message is Map) text = message['content'];
      }
    }
    if (text is! String || text.trim().isEmpty) {
      throw const GroqException('The answer had no text');
    }
    return text.trim();
  }
}
